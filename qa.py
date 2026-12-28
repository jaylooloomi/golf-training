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
import re,xml.etree.ElementTree as ET
def choose(title,tag):
 xml=sh('uiautomator dump /sdcard/p.xml >/dev/null; cat /sdcard/p.xml')
 (out/(tag+'.xml')).write_text(xml)
 if '<?xml' not in xml:return False
 for e in ET.fromstring(xml[xml.index('<?xml'):]).iter('node'):
  if title.lower() in (e.get('text','')+' '+e.get('content-desc','')).lower():
   a,b,c,d=map(int,re.findall(r'\d+',e.get('bounds')))
   tap((a+c)//2,(b+d)//2,1)
   return True
 return False
tap(320,60);tap(284,208);shot('kr')
start()
tap(180,645,7);shot("ended")
tap(140,646,.2);shot("scrub")
tap(39,646,.3);shot("resumed")
tap(39,646,.15);shot("paused")
time.sleep(1);shot('still')
start()
def pick(path,tag):
 name=tag+'.mp4'
 adb("push",path,"/sdcard/Download/"+name)
 sh("am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/"+name)
 time.sleep(2)
 tap(137,700,2)
 shot(tag+"picker")
 if not choose(tag,tag+'recent'):
  tap(25,48)
  choose("Downloads",tag+"drawer")
  shot(tag+"files")
  if not choose(tag,tag+"downloads"):tap(85,180)
 time.sleep(7);shot(tag+"result")
pick('viewer/straight.mp4','golfshot')
tap(305,700);shot("saved")
tap(100,720,6);shot("replayed")
start()
tap(305,700);shot("persisted")
tap(320,722);shot("confirm")
tap(185,440);shot("keep")
start()
tap(305,700);tap(320,722);tap(262,440);shot("afterdelete")
start()
tap(55,700,3);tap(180,705,3);shot("recording")
tap(180,705,2);shot("recorded")
tap(308,705,7);shot("camresult")
start()
for name in ['landscape','longclip','repeat']:
 if Path('/tmp/'+name+'.mp4').exists():pick('/tmp/'+name+'.mp4',name)
 start()
(out/"runtime.log").write_text(sh("logcat -d -v brief | grep -Ei 'flutter|fairway|AndroidRuntime|MediaCodec|ExoPlayer|FATAL EXCEPTION'"))
