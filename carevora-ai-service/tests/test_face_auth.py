import base64
import io
import os
import sys
import unittest
from PIL import Image

current_dir = os.path.dirname(os.path.abspath(__file__))
parent_dir = os.path.dirname(current_dir)
if parent_dir not in sys.path:
    sys.path.insert(0, parent_dir)

from face_auth import cosine_similarity, decode_base64_image, extract_face_embedding


class TestFaceAuth(unittest.TestCase):
    def _load_asset(self, filename: str) -> bytes:
        path = os.path.join(parent_dir, "..", "assets", "images", "landing", filename)
        with open(path, "rb") as f:
            return f.read()

    def test_extract_and_match_same_vs_different_person(self):
        neutral = extract_face_embedding(self._load_asset("senior_neutral_calm_face.jpg"))
        happy = extract_face_embedding(self._load_asset("senior_happy_face.jpg"))
        other = extract_face_embedding(self._load_asset("testimonial_2.jpg"))

        self.assertEqual(neutral["status"], "success")
        self.assertEqual(happy["status"], "success")
        self.assertEqual(other["status"], "success")

        same_sim = cosine_similarity(neutral["embedding"], happy["embedding"])
        diff_sim = cosine_similarity(neutral["embedding"], other["embedding"])
        threshold = neutral["recommended_threshold"]

        self.assertGreaterEqual(same_sim, threshold)
        self.assertLess(diff_sim, threshold)

    def test_rejects_blank_image(self):
        buf = io.BytesIO()
        Image.new("RGB", (200, 200), (200, 200, 200)).save(buf, format="JPEG")
        res = extract_face_embedding(buf.getvalue())
        self.assertEqual(res["status"], "no_face")

    def test_decode_data_url(self):
        raw = b"hello-face"
        data_url = "data:image/jpeg;base64," + base64.b64encode(raw).decode("ascii")
        self.assertEqual(decode_base64_image(data_url), raw)


if __name__ == "__main__":
    unittest.main()
