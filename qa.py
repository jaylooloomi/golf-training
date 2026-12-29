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
 sh('am force-stop com.google.android.documentsui; input keyevent 3; am force-stop '+pkg)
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
  if title.lower() in e.get('text','').lower():
   a,b,c,d=map(int,re.findall(r'\d+',e.get('bounds')))
   tap((a+c)//2,(b+d)//2,1)
   return True
 return False
import sys
suite=sys.argv[1]
def logs():
 (out/"runtime.log").write_text(sh("logcat -d -v brief | grep -Ei 'flutter|fairway|AndroidRuntime|MediaCodec|ExoPlayer|FATAL EXCEPTION|FileUtils|Exception|FieldQA|qa.field|camera|picker|FileUri|Permission Denial'"))
def state(tag):
 (out/(tag+".txt")).write_text(sh("dumpsys media.player | head -85"))
def history(tag):
 tap(305,700);shot(tag)
if suite=='lab':
 shot('home')
 tap(226,59,1);shot('dashboard')
 tap(110,719);shot('practice')
 tap(314,218);shot('multi')
 tap(322,718);shot('settings')
 tap(260,716);shot('stats')
 back()
 print(adb("install","fixture/fixture.apk"))
 for p in ['com.google.android.documentsui','com.google.android.apps.photos','com.google.android.apps.docs']:
  sh('pm disable-user --user 0 '+p+' || true')
 sh('run-as qa.field mkdir -p files; echo repeat | run-as qa.field tee files/name')
 tap(137,700);tap(98,665,15);shot('repeated')
 tap(63,118,1);shot('next')
 tap(318,118);shot('analysis')
 back();start()
 tap(223,60);shot('totals')
 tap(252,720);shot('statResult')
 logs()
elif suite=='camera':
 shot('home')
 sh('pm grant '+pkg+' android.permission.CAMERA')
 tap(54,700,7);shot("ready")
 tap(180,700,4);shot("rec")
 tap(180,700,6);shot("stopping")
 time.sleep(13);shot("analysis")
 start();history("stored");back()
 tap(180,645,10);tap(318,118);shot("analysisTab")
 tap(103,498,5);shot("pose")
 start()
 adb("push","viewer/straight.mp4","/sdcard/Download/shot.mp4")
 sh("am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/shot.mp4")
 time.sleep(6)
 for pos,label in [(722,'files'),(668,'gallery')]:
  start()
  tap(138,700);shot(label+'choice')
  tap(100,pos,3);shot(label+'picker')
  if not choose('shot.mp4',label+'recent'):
   tap(26,55);choose('Downloads',label+'drawer')
   shot(label+'dir')
   choose('shot.mp4',label+'list')
  time.sleep(2)
  if 'documentsui' in sh('dumpsys window | grep mCurrentFocus'):
   tap(80,366,2)
  time.sleep(10);shot(label+'import')
  if 'documentsui' in sh('dumpsys window | grep mCurrentFocus'):back()
 logs()
elif suite=='audio':
 for i in [1,2,3,4,5,6,0,1]:
  tap(272,60);tap(255,50+48*i,2)
  shot("music"+str(i));state('sound'+str(i))
 for i in range(6):
  tap(220,700);tap(115,443+i*56,10)
  shot('demo'+str(i))
  if i==0:
   state('playing');tap(310,640);shot('speed');tap(115,644,.2);shot("seek")
 logs()
else:
 print(adb("install","fixture/fixture.apk"))
 for p in ['com.google.android.documentsui','com.android.documentsui','com.android.camera2','com.google.android.GoogleCamera','com.google.android.apps.photos','com.google.android.apps.docs']:
  print(sh('pm disable-user --user 0 '+p+' || true'))
 def provide(name,cam=False):
  print(sh('echo '+name+' | run-as qa.field tee files_name'))
  sh('run-as qa.field mkdir -p files; run-as qa.field cp files_name files/name')
  print(sh("run-as qa.field cat files/name"))
  tap(137,700);tap(98,665,2)
  shot(name+'launch'+str(cam))
  if 'Resolver' in sh("dumpsys window | grep mCurrentFocus"):
   choose('Fixture','resolver'+name)
   choose('Just once','once'+name)
  time.sleep(11)
  shot(name+'result'+str(cam))
 provide('shot')
 tap(305,700);shot("saved")
 tap(100,720,10);shot("replayed")
 start()
 tap(305,700);shot("persisted")
 tap(316,722);shot("confirm")
 tap(192,415);shot("keep")
 start()
 tap(305,700);tap(316,722);tap(264,415);shot("afterdelete")
 start()
 for name in ['landscape','longclip','repeat']:
  tap(180,645,9);provide(name);tap(305,700);shot(name+"history");start()
 tap(305,700);shot("finalhistory")
 (out/"runtime.log").write_text(sh("logcat -d -v brief | grep -Ei 'flutter|fairway|AndroidRuntime|MediaCodec|ExoPlayer|FATAL EXCEPTION|FileUtils|Exception|FieldQA|qa.field|picker|FileUri|Permission Denial'"))

assert not any(k in (out/'runtime.log').read_text() for k in ['FATAL EXCEPTION','Unhandled Exception'])
