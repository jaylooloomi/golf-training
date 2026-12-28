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
print(adb("install","fixture/fixture.apk"))
for p in ['com.google.android.documentsui','com.android.documentsui','com.android.camera2','com.google.android.GoogleCamera','com.google.android.apps.photos','com.google.android.apps.docs']:
 print(sh('pm disable-user --user 0 '+p+' || true'))
def provide(name,cam=False):
 print(sh('echo '+name+' | run-as qa.field tee files_name'))
 sh('run-as qa.field mkdir -p files; run-as qa.field cp files_name files/name')
 print(sh("run-as qa.field cat files/name"))
 tap(55 if cam else 137,700,2)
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
