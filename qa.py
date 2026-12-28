from pathlib import Path
import time,subprocess
out=Path("evidence")
pkg="com.jaylooloomi.fairway"
def adb(*args):
 return subprocess.check_output(["adb",*args],timeout=60)
def sh(s):
 return adb("shell",s).decode(errors="replace")
def tap(x,y,sec=.65):
 sh(f"input tap {x} {y}")
 time.sleep(sec)
def shot(name):
 print(name,flush=True)
 (out/(name+".png")).write_bytes(adb("exec-out","screencap","-p"))
def start():
 sh("am force-stop "+pkg)
 print(sh("am start -W -n "+pkg+"/.MainActivity"))
 time.sleep(3)
def back():
 sh("input keyevent 4")
 time.sleep(.6)
sh("wm density 160; wm size 360x800")
time.sleep(2)
(out/"install.txt").write_bytes(adb("install","-r","app-release.apk"))
sh("logcat -c")
start()
import array,math
sh('input keyevent 24 24 24 24 24; sleep 4')
for i in [0,1,2,3,4,5,6,0]:
 name='baseline' if i==0 and not (out/'baseline.txt').exists() else f'mode{i}'
 if name!='baseline':
  tap(274,60);tap(250,48+48*i,2)
 shot(name)
 proc=subprocess.Popen(['parec','-d','fieldqa.monitor','--format=s16le','--rate=16000','--channels=1','--raw'],stdout=subprocess.PIPE)
 payload=proc.stdout.read(64000)
 proc.terminate()
 samples=array.array('h',payload)
 rms=math.sqrt(sum(x*x for x in samples)/len(samples))
 with (out/'levels.log').open('a') as f:print(name,rms,max(samples),file=f)
 (out/(name+'.txt')).write_text(sh('dumpsys media.player; dumpsys audio | grep AudioPlaybackConfiguration'))
(out/'audio.log').write_text(sh("logcat -d -v brief | grep -Ei 'flutter|MediaPlayer|audiotrack|AudioFlinger|MediaFocus|FATAL EXCEPTION'"))
