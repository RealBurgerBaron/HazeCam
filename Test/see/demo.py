# What the network says about Test/demo.jpg, for the comparison on a Mac
import json, os, sys, numpy as np, torch
sys.path.insert(0, os.path.dirname(__file__)); from net import *; from PIL import Image, ImageOps
f = FromFile("Resources/Scenes.mlmodel"); p = f(torch.from_numpy(squeeze(Image.open("Test/demo.jpg").convert("RGB"))).permute(2, 0, 1)[None])[0]
json.dump({k: round(float(x), 5) for k, x in zip(KINDS, p)}, open("Test/see/demo.json", "w")); print(open("Test/see/demo.json").read()); print(f.notes)
