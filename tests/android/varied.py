"""Stream 125 consecutive cases from validation-20000 into a single tracker."""
import json, subprocess, sys, time
from pathlib import Path
import av

bench=Path('.build/bench')
start=time.perf_counter()
proc=subprocess.Popen(['java','-cp',str(bench),'com.jaylooloomi.fairway.Century',
                       str(bench/'flight.so'),'60','540','960'],
                      stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=False)
expected=[]
for i in range(125):
    directory=Path('runs/validation-20000')/f'{i+1:04d}'
    truth=json.loads((directory/'truth.json').read_text())
    if truth['impact'] is not None:
        expected.append(i*108+54+round(truth['impact']*60))
    with av.open(str(directory/'input.mp4')) as movie:
        for j,frame in enumerate(movie.decode(video=0)):
            y=frame.to_ndarray(format='yuv420p')[:960,:540].tobytes()
            if j==0:
                for _ in range(54):
                    proc.stdin.write(y)
            proc.stdin.write(y)
        assert j==53
proc.stdin.close()
*lines,last=proc.stdout.read().decode().splitlines()
assert proc.wait()==0
hits=[int(line.split()[1]) for line in lines]
miss=[x for x in expected if not any(abs(x-y)<=6 for y in hits)]
extra=[x for x in hits if not any(abs(x-y)<=6 for y in expected)]
result=dict(seconds=time.perf_counter()-start,summary=last,miss=miss,extra=extra)
print(result)
Path(sys.argv[1]).write_text(json.dumps(dict(**result,hits=hits,expected=expected),indent=2))
assert len(expected)==len(hits)==100 and not miss and not extra and last.split()[1]=='13500'
