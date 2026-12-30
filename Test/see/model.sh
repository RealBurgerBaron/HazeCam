# Downloads Apple's own small YOLOv3 and compiles it into the folder given
set -euo pipefail
T=$(mktemp -d)
curl -fsSL --retry 4 -o "$T/Things.mlmodel" https://ml-assets.apple.com/coreml/models/Image/ObjectDetection/YOLOv3Tiny/YOLOv3TinyFP16.mlmodel
shasum -a 256 "$T/Things.mlmodel"
xcrun coremlc compile "$T/Things.mlmodel" "$1" --platform "$2" --deployment-target "$3"
du -sk "$1/Things.mlmodelc"; ls -l "$1/Things.mlmodelc"
