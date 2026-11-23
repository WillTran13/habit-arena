# Data

`canonical_face_model.obj` is MediaPipe's canonical face model, an average adult
face (468 points), from https://github.com/google-ai-edge/mediapipe
(`mediapipe/modules/face_geometry/data/canonical_face_model.obj`).
It is used unchanged under the Apache License 2.0; see `LICENSE-mediapipe.txt`.
`face.py` smooths it and turns it into a height map; `head.py` reshapes that into
the slim foundation head.
