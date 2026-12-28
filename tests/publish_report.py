"""Validate the complete local run before exporting compact evidence to reports/."""
import argparse
import csv
from hashlib import sha256
import json
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from evaluation.run import SUITES, SCENES, summary
from evaluation.score import score


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read(path):
    return json.loads(path.read_text())


def digest(path):
    return sha256(Path(path).read_bytes()).hexdigest()


def checked(name, revision):
    start, size = SUITES[name]
    if name in ('holdout', 'final'):
        start += 100000*revision
    path = Path('runs')/f'{name}-{start}'
    report = read(path/'report.json')
    require(report['accepted'] and report['suite']==name, name+' rejected')
    require(len(report['cases']) == size and report['start']==start, 'suite incomplete')
    for src, expected in report['sources'].items():
        require(digest(src)==expected, 'source changed since run: '+src)
    for i,r in enumerate(report['cases']):
        require(r['seed']==start+i and r['id']==i+1, 'seed or ordering changed')
        p = path/f'{i+1:04d}'
        require(digest(p/'prediction.json')==r['prediction_sha256'], 'predictions changed')
        require(digest(p/'input.mp4')==r['video_sha256'], 'video changed')
        calculated = score(read(p/'truth.json'), read(p/'prediction.json'), r['width'])
        require(all(r[k]==v for k,v in calculated.items()), 'rescoring mismatch')
        if name=='final':
            require(r['scene']==SCENES[i%6] and r['passed'] and r['fps']==120 and r['width']==1080,
                    f'final case {i+1} rejected')
    require(report['summary']==summary(report['cases']), 'summary mismatch')
    return path, report


def checked_final(revision):
    root, final = checked('final', revision)
    if revision == 0:
        expected = read(Path('tests/fixtures/replay-hashes.json'))['final']
        actual = {str(row['seed']): row['video_sha256'] for row in final['cases']}
        require(actual == expected, 'original 30 films changed')
    swift = read(root/'parity.json')
    require(len(swift)==31 and swift[-1]['rotated'], 'missing Swift evidence')
    for a in swift:
        p = read(root/a['clip']/'prediction.json')
        require(a['max_error']<=1 and a['hits']==p['hits'] and a['frames']==len(p['frames']),
                'Swift comparison failed')
    require([a['clip'] for a in swift[:-1]]==[f'{i:04d}' for i in range(1,31)], 'Swift clip list')
    return root, final


def main(revision, recheck_original=False):
    out = Path('reports')
    out.mkdir(exist_ok=True)
    batch, all_rows = {}, []
    for name in ('dev','validation','holdout'):
        _, result = checked(name, revision)
        all_rows.extend(result['cases'])
        batch[name] = result['summary']
    batch['combined'] = summary(all_rows)
    require(len(all_rows)==1000 and batch['combined']['empty']==200,'batch composition')
    root, final = checked_final(revision)
    if recheck_original and revision:
        original, original_report = checked_final(0)
        shutil.copyfile(root/'report.json',out/'final-fresh.json')
        shutil.copyfile(root/'parity.json',out/'swift-fresh.json')
        print('Verified independent 30', final['summary'])
        root, final = original, original_report
    batch['strata'] = {key:summary([r for r in all_rows if r['scene']==key]) for key in SCENES}
    batch['night'] = summary([r for r in all_rows if r['night']])
    batch['day'] = summary([r for r in all_rows if not r['night']])
    (out/'batch.json').write_text(json.dumps(batch,indent=2)+'\n')
    with (out/'batch.csv').open('w',newline='') as file:
        keys = ['seed','scene','night','variant','passed','visible','correct','missed',
                'delay_ms','p95','coverage','video_sha256','prediction_sha256']
        writer=csv.DictWriter(file,keys,extrasaction='ignore',lineterminator='\n')
        writer.writeheader()
        writer.writerows(all_rows)
    shutil.copyfile(root/'report.json',out/'final.json')
    shutil.copyfile(root/'parity.json',out/'swift.json')
    print('Verified all 1000 cases, 30 final passes and Swift parity.')
    print('Batch',batch['combined'])
    print('Final',final['summary'])


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--revision',type=int,default=0)
    parser.add_argument('--recheck-original', action='store_true',
                        help='Keep final.json on the original 30 and export the new set separately')
    args = parser.parse_args()
    main(args.revision, args.recheck_original)
