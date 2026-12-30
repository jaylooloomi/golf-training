"""Android tracker on the host. Measure decode + JVM + JNI, not Android MediaCodec."""
import json, subprocess as sp, sys, time
from pathlib import Path

out = Path(sys.argv[1])
out.mkdir(exist_ok=True,parents=True)
bench = Path('.build/bench')
cases = ['straight','left','right','occlusion','clutter']

def measure(path, fps):
    start = time.perf_counter()
    with sp.Popen(['ffmpeg','-loglevel','error','-threads','2','-i',str(path),'-vf','extractplanes=y','-f','rawvideo','-'],stdout=sp.PIPE) as decode:
        text=sp.check_output(['java','-cp',str(bench),'com.jaylooloomi.fairway.Century',
                              str(bench/'flight.so'),str(fps)],stdin=decode.stdout,text=True)
        assert decode.wait()==0
    elapsed=time.perf_counter()-start
    *hits,last=text.splitlines()
    _,count,ms=last.split()
    return dict(seconds=round(elapsed,4),jni_ms=round(float(ms),3),frames=int(count),hits=[int(h.split()[1]) for h in hits])

if 'single' in sys.argv:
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
