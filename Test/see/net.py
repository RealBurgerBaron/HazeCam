# The scene network: how it is built, turned into a Core ML file for iOS 13, and read back from that file without a Mac.
import json, sys
import numpy as np, torch, torch.nn as nn, torch.nn.functional as F
KINDS = ["treat", "sign", "shopWindow", "vending", "lantern", "corridor", "trainWindow", "shelves", "station", "crosswalk", "view", "street", "mirror", "detail", "none"]
SIDE = 224

class Scenes(nn.Module):
    """Takes the picture as Core ML hands it over: red, green, blue from 0 to 255."""
    def __init__(s, name, pretrained=True):
        super().__init__(); import torchvision.models as M
        if name == "mobilenet_v2": m = M.mobilenet_v2(weights="IMAGENET1K_V2" if pretrained else None); s.body = m.features; wide = 1280
        else: m = M.mobilenet_v3_large(weights="IMAGENET1K_V2" if pretrained else None); s.body = m.features; wide = 960
        s.name, s.head, s.drop, s.heat = name, nn.Linear(wide, len(KINDS)), nn.Dropout(0.3), 1.0
        s.register_buffer("mean", torch.tensor([123.675, 116.28, 103.53]).view(1, 3, 1, 1)); s.register_buffer("scale", 1 / torch.tensor([58.395, 57.12, 57.375]).view(1, 3, 1, 1))
        for q in s.modules():
            if isinstance(q, nn.BatchNorm2d): q.eval()
    def pooled(s, x): return s.body((x - s.mean) * s.scale).mean((2, 3))
    def logits(s, x): return s.head(s.drop(s.pooled(x)))
    def forward(s, x): return F.softmax(s.logits(x) / s.heat, 1)

def squeeze(pic, box=None):
    """What VNCoreMLRequest does with .scaleFill: the whole region becomes 224 x 224."""
    from PIL import Image
    return np.asarray(pic.resize((SIDE, SIDE), Image.BILINEAR, box=box), np.float32)

def convert(net, path, notes):
    import coremltools as ct
    from coremltools.models.neural_network import quantization_utils as Q
    net = net.eval(); t = torch.jit.trace(net, torch.rand(1, 3, SIDE, SIDE) * 255)
    m = ct.convert(t, convert_to="neuralnetwork", minimum_deployment_target=ct.target.iOS13, inputs=[ct.ImageType(name="image", shape=(1, 3, SIDE, SIDE), scale=1, bias=[0, 0, 0], color_layout=ct.colorlayout.RGB)],
                   classifier_config=ct.ClassifierConfig(KINDS))
    q = Q.quantize_weights(m, 16); spec = q if not hasattr(q, "get_spec") else q.get_spec()
    spec.description.metadata.shortDescription = "Names the scene in a picture. Trained on public photos from Wikimedia Commons."
    for k, v in notes.items(): spec.description.metadata.userDefined[k] = v
    ct.utils.save_spec(spec, path); return spec

class FromFile:
    """Runs a Core ML neural network file with torch, layer by layer, as its format describes."""
    def __init__(s, path):
        from coremltools.proto import Model_pb2
        s.spec = Model_pb2.Model(); s.spec.ParseFromString(open(path, "rb").read()); s.net = s.spec.neuralNetworkClassifier; s.kept = {}
        s.kinds = list(s.net.stringClassLabels.vector); s.notes = dict(s.spec.description.metadata.userDefined)
    def about(s):
        n = {}
        for l in s.net.layers: k = l.WhichOneof("layer"); n[k] = n.get(k, 0) + 1
        p = s.net.preprocessing; i = s.spec.description.input[0].type.imageType
        return f"specification {s.spec.specificationVersion} (iOS 13 reads up to 4); layers {n}; image {i.width}x{i.height} colours {i.colorSpace} (20 is RGB); scale {[a.scaler.channelScale for a in p]} bias {[(a.scaler.redBias, a.scaler.greenBias, a.scaler.blueBias) for a in p]}; answers {[o.name for o in s.spec.description.output]}"
    def numbers(s, w, shape):
        a = np.frombuffer(w.float16Value, "<f2").astype(np.float32) if w.float16Value else np.array(w.floatValue, np.float32)
        return torch.from_numpy(a.copy()).view(*shape)
    @torch.no_grad()
    def __call__(s, x):
        for a in s.net.preprocessing:
            c = a.scaler; x = x * c.channelScale + torch.tensor([c.redBias, c.greenBias, c.blueBias]).view(1, 3, 1, 1)
        v = {s.spec.description.input[0].name: x}
        for n, l in enumerate(s.net.layers):
            k = l.WhichOneof("layer"); p = getattr(l, k); a = [v[i] for i in l.input]; y = None
            if n not in s.kept: s.kept[n] = s.prepare(k, p)
            w = s.kept[n]
            if k == "convolution":
                assert not p.isDeconvolution
                g = p.valid.paddingAmounts.borderAmounts if p.WhichOneof("ConvolutionPaddingType") == "valid" else None; assert g is not None
                x = F.pad(a[0], (g[1].startEdgeSize, g[1].endEdgeSize, g[0].startEdgeSize, g[0].endEdgeSize)) if len(g) else a[0]
                y = F.conv2d(x, w[0], w[1], tuple(p.stride) or 1, 0, tuple(p.dilationFactor) or 1, max(1, p.nGroups))
            elif k == "batchnorm": y = (a[0] - w[1]) / torch.sqrt(w[2] + p.epsilon) * w[0] + w[3]
            elif k == "activation":
                q = p.WhichOneof("NonlinearityType"); z = getattr(p, q)
                y = {"ReLU": lambda: F.relu(a[0]), "thresholdedReLU": lambda: a[0] * (a[0] > z.alpha), "linear": lambda: z.alpha * a[0] + z.beta, "sigmoidHard": lambda: (z.alpha * a[0] + z.beta).clamp(0, 1)}[q]()
            elif k == "clip": y = a[0].clamp(p.minVal, p.maxVal)
            elif k == "unary":
                y = p.scale * a[0] + p.shift
                if p.type == 7: y = y.clamp(min=p.alpha)           # threshold
                else: raise ValueError(("unary", p.type))
            elif k in ("add", "multiply"):
                y = a[0] if len(a) == 1 else None
                if y is None:
                    y = a[0]
                    for b in a[1:]: y = y + b if k == "add" else y * b
                elif k == "add": y = y + p.alpha
                else: y = y * p.alpha
            elif k == "addBroadcastable": y = sum(a[1:], a[0])
            elif k == "multiplyBroadcastable":
                y = a[0]
                for b in a[1:]: y = y * b
            elif k in ("loadConstantND", "loadConstant"): y = w[0]
            elif k == "bias": y = a[0] + w[0]
            elif k == "scale": y = a[0] * w[0] + (w[1] if p.hasBias else 0)
            elif k == "pooling": assert p.globalPooling and p.type == 1; y = a[0].mean((2, 3), keepdim=True)
            elif k == "reduceMean": y = a[0].mean(tuple(p.axes), keepdim=p.keepDims)
            elif k == "innerProduct": y = F.linear(a[0].flatten(1), w[0], w[1])
            elif k in ("squeeze", "flattenTo2D", "flatten"): y = a[0].flatten(1)
            elif k in ("softmax", "softmaxND"): y = F.softmax(a[0].flatten(1), 1)
            else: raise ValueError(k)
            v[l.output[0]] = y
        return y
    def prepare(s, k, p):
        if k == "convolution": return s.numbers(p.weights, (p.outputChannels, p.kernelChannels, *p.kernelSize)), s.numbers(p.bias, (-1,)) if p.hasBias else None
        if k == "batchnorm": return [s.numbers(q, (1, -1, 1, 1)) for q in (p.gamma, p.mean, p.variance, p.beta)]
        if k == "innerProduct": return s.numbers(p.weights, (p.outputChannels, p.inputChannels)), s.numbers(p.bias, (-1,)) if p.hasBias else None
        if k in ("loadConstantND", "loadConstant"): return [s.numbers(p.data, tuple(p.shape))]
        if k == "bias": return [s.numbers(p.bias, tuple(p.shape))]
        if k == "scale": return [s.numbers(p.scale, tuple(p.shapeScale)), s.numbers(p.bias, tuple(p.shapeBias)) if p.hasBias else None]

if __name__ == "__main__":
    for name in ("mobilenet_v2", "mobilenet_v3_large"):
        net = Scenes(name, pretrained=False).eval(); net.heat = 1.3; convert(net, "/tmp/x.mlmodel", {"sure": "[]"}); f = FromFile("/tmp/x.mlmodel"); print(name, f.about())
        x = torch.rand(2, 3, SIDE, SIDE) * 255; print("largest difference", float((f(x[:1]) - net(x[:1])).abs().max())); import os; print(os.path.getsize("/tmp/x.mlmodel") // 1024, "KB")
