#!/usr/bin/env python3
"""Exercise native evidence checks on a disposable filesystem."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from audit_check import REQUIRED, verify

class AuditTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory();self.root=Path(self.temp.name)
        (self.root/'.autonomous').mkdir()
        self.data={}
        for platform in ('android','ios'):
            (self.root/platform).mkdir();source=self.root/platform/'source.txt';source.write_text(platform)
            self.data[platform]=[{'area':area,'source':platform+'/source.txt','source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'finding':'fixture','verification':'fixture','limitations':'not runtime evidence'} for area in sorted(REQUIRED)]
        self.save()
    def tearDown(self):self.temp.cleanup()
    def save(self):(self.root/'.autonomous/evidence.json').write_text(json.dumps(self.data))
    def test_valid_source_bound_coverage(self):self.assertEqual(verify(self.root),2)
    def test_missing_area(self):
        self.data['ios'].pop();self.save()
        with self.assertRaisesRegex(ValueError,'missing coverage'):verify(self.root)
    def test_fabricated_source(self):
        self.data['android'][0]['source']='android/missing.kt';self.save()
        with self.assertRaisesRegex(ValueError,'source is missing'):verify(self.root)
    def test_stale_evidence(self):
        (self.root/'android/source.txt').write_text('updated source')
        with self.assertRaisesRegex(ValueError,'source changed'):verify(self.root)
    def test_cross_platform_source(self):
        self.data['android'][0]['source']='ios/source.txt';self.save()
        with self.assertRaisesRegex(ValueError,'declared platform'):verify(self.root)
    def test_symlink_source(self):
        path=self.root/'android/source.txt';path.unlink();path.symlink_to(self.root/'ios/source.txt')
        with self.assertRaisesRegex(ValueError,'outside the project'):verify(self.root)

if __name__=='__main__':unittest.main(verbosity=2)
