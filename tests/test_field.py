import unittest
from evaluation.field import field_report, TARGETS


class FieldTests(unittest.TestCase):
    def test_missing_labels_not_scored(self):
        result = field_report([dict(id=1, device="test", actual="")])
        self.assertIsNone(result['single_hit_rate'])
        self.assertIsNone(result['coverage'])
        self.assertIsNone(result['false_positive_rate'])
        self.assertEqual(sum(result['remaining'].values()), 700)

    def test_split(self):
        data = [dict(id=i, device='test', actual=a, hits=h, ms=i*10)
                for i, (a, h) in enumerate([('1', 1), ('1', 0), ('0', 1), ('2', 2)])]
        data[0].update(visible="20", covered="19", cohort="day")
        result = field_report(data)
        self.assertEqual(result['single_hit_rate'], .5)
        self.assertEqual(result['coverage'], .95)
        self.assertEqual(result['false_positive_rate'], 1)
        self.assertEqual(result['multi_excluded'], 1)
        self.assertEqual(result['analysis_p95_ms'], 20)
        self.assertEqual(result['remaining']['day'], TARGETS['day']-1)
        with self.assertRaises(ValueError):
            field_report(data+data)

    def test_csv_validation(self):
        import csv
        from io import StringIO
        header = 'device,id,actual,hits,ms,visible,covered\n'
        for data, error in [('wrong\n', '1.*device'),
                            (header+'d,1', '2.*欄數不足.*actual'),
                            (header+'d,1,1,1,3,1,2', '2.*covered'),
                            (header+',1,1,1,3,,', '2.*device'),
                            (header+'d, ,1,1,3,,', '2.*id'),
                            (header+'d,1,1,1,3,,1', '2.*visible'),
                            (header+'d,1,1,1,nan,,', '2.*ms'),
                            (header+'d,1,1,1.2,3,,', '2.*hits'),
                            (header+'d,1,1,1,3,,,extra', '2.*多餘欄位')]:
            with self.subTest(data=data), self.assertRaisesRegex(ValueError, error):
                field_report(csv.DictReader(StringIO(data)))
        rows = csv.DictReader(StringIO(header+'d,1,,0,5,,'))
        self.assertEqual(field_report(rows)['unreviewed'], 1)

    def test_truncated_csv_cli(self):
        import subprocess
        import sys
        from pathlib import Path
        from tempfile import TemporaryDirectory
        with TemporaryDirectory() as tmp:
            path = Path(tmp) / 'broken.csv'
            path.write_text('device,id,actual,hits,ms\nd,1,1,1,"35')
            result = subprocess.run([sys.executable, '-m', 'evaluation.field', str(path)],
                                    capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(result.stdout, '')
            self.assertEqual(len(result.stderr.splitlines()), 1)
            self.assertIn('第 2 列', result.stderr)
            self.assertIn('引號未閉合', result.stderr)
