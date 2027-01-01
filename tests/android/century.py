"""Android tracker on the host. Measure decode + JVM + JNI, not Android MediaCodec."""
import json, subprocess as sp, sys, time
from pathlib import Path

out = Path(sys.argv[1])
out.mkdir(exist_ok=True,parents=True)
bench = Path('.build/bench')
cases = ['straight','left','right','occlusion','clutter']

def measure(path, fps, width=1080, height=1920):
    start = time.perf_counter()
    with sp.Popen(['ffmpeg','-loglevel','error','-threads','2','-i',str(path),'-vf','extractplanes=y','-f','rawvideo','-'],stdout=sp.PIPE) as decode:
        text=sp.check_output(['java','-cp',str(bench),'com.jaylooloomi.fairway.Century',
                              str(bench/'flight.so'),str(fps),str(width),str(height)],stdin=decode.stdout,text=True)
        assert decode.wait()==0
    elapsed=time.perf_counter()-start
    *hits,last=text.splitlines()
    _,count,ms=last.split()
    return dict(seconds=round(elapsed,4),jni_ms=round(float(ms),3),frames=int(count),hits=[int(h.split()[1]) for h in hits])

if 'five' in sys.argv:
    # Last GOP starts at 25 s in the 30 s endurance clips.
    samples=[]
    for case in cases:
        source=bench/'endurance'/(case+'.mp4')
        clip=source.with_suffix('.short.mp4')
        sp.run(['ffmpeg','-v','error','-y','-ss','25','-i',str(source),'-c','copy',str(clip)],check=True)
    for i in range(100):
        case=cases[i%len(cases)]
        result=measure(bench/'endurance'/(case+'.short.mp4'),30,720,1280)
        samples.append(dict(scene=case,**result))
    (out/'five.json').write_text(json.dumps(samples,indent=2))
    assert all(s['frames']==150 and len(s['hits'])==1 and abs(s['hits'][0]-131)<=3 and s['seconds']<3 for s in samples)
elif 'independent' in sys.argv:
    trials=[]
    for batch in ('final-40000','final-140000'):
        for path in sorted((Path('runs')/batch).glob('*/input.mp4')):
            truth=json.loads(path.with_name('truth.json').read_text())['impact']
            result=measure(path,120)
            hits=result['hits']
            correct=(not hits if truth is None else len(hits)==1 and abs(hits[0]/120-truth)<=.10)
            trials.append(dict(case=batch+'/'+path.parent.name,impact=truth,correct=correct,**result))
    (out/'independent.json').write_text(json.dumps(trials,indent=2))
    print(len(trials),sum(t['correct'] for t in trials),max(t['seconds'] for t in trials))
    assert len(trials)==60 and all(t['correct'] and t['seconds']<3 and t['frames']==108 for t in trials)
elif 'endurance' in sys.argv:
    result=measure(bench/'endurance/fifty.mp4',30,720,1280)
    (out/'endurance.json').write_text(json.dumps(result,indent=2))
    print(result)
    assert result['frames']==90000 and len(result['hits'])==100
    assert all(abs(frame-(900*i+881))<=3 for i,frame in enumerate(result['hits']))
elif 'single' in sys.argv:
    samples=[]
    for i in range(int(sys.argv[3])):
        case=cases[i%5]
        result=measure(Path('viewer')/(case+'.mp4'),120)
        print(case,result,flush=True)
        samples.append(dict(scene=case,**result))
    (out/'single.json').write_text(json.dumps(samples,indent=2))
    assert all(s['frames']==108 and len(s['hits'])==1 and s['seconds']<3 for s in samples)
else:
    movie=bench/'hundred.mp4'
    result=measure(movie,30)
    (out/'hundred.json').write_text(json.dumps(result,indent=2))
    print(result)
    assert result['frames']==5400 and len(result['hits'])==100
    assert all(abs(frame-(54*i+35))<=3 for i,frame in enumerate(result['hits']))
