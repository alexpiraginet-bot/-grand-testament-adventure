"""Recover 3-D facial landmarks from an original, clothed character reference.
Uses the MediaPipe face landmarker in IMAGE mode. Writes only coordinates.
"""
import json,sys
from pathlib import Path
import mediapipe as mp
from mediapipe.tasks.python import vision
from mediapipe.tasks.python import BaseOptions

def measure(detector,source):
    image=mp.Image.create_from_file(str(source))
    faces=detector.detect(image).face_landmarks
    if len(faces)!=1: raise ValueError(f'Expected one face in {source}, got {len(faces)}')
    return [[p.x,p.y,p.z] for p in faces[0]]

if __name__=='__main__':
    settings=vision.FaceLandmarkerOptions(base_options=BaseOptions(model_asset_path=sys.argv[1]),num_faces=1)
    with vision.FaceLandmarker.create_from_options(settings) as detector:
        for source in map(Path,sys.argv[2:]):
            marks=measure(detector,source)
            print(source,len(marks),flush=True)
            source.with_suffix('.landmarks.json').write_text(json.dumps(marks))
