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
