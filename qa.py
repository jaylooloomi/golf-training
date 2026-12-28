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
tap(55,700,4);shot('cam')
tap(180,705,3);shot("recording")
tap(180,705,3);shot("recorded")
tap(310,705,9);shot("camresult")
start()
sh("pm clear "+pkg)
start()
def pick(path,tag):
 uri=sh("content insert --uri content://media/external/video/media --bind _display_name:s:"+tag+".mp4 --bind mime_type:s:video/mp4 --bind relative_path:s:Movies/ --bind is_pending:i:1")
 print(uri)
 row=sh("content query --uri content://media/external/video/media --projection _id:_display_name")
 print(row)
 idx=re.findall(r'_id=(\d+), _display_name='+tag,row)
 if idx:
  addr="content://media/external/video/media/"+idx[0]
  subprocess.run(['adb','shell','content write --uri '+addr],input=Path(path).read_bytes(),check=True)
  sh("content update --uri "+addr+" --bind is_pending:i:0")
 else:
  adb('push',path,'/sdcard/Movies/'+tag+'.mp4')
  sh("am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Movies/"+tag+".mp4")
 time.sleep(5)
 print(sh('content query --uri content://media/external/video/media --projection _id:_display_name:_size:duration'))
 tap(137,700,3)
 shot(tag+"picker")
 choose(tag,tag+"recent")
 time.sleep(2)
 if 'documentsui' in sh('dumpsys window | grep mCurrentFocus'):
  tap(78,392,2)
 if 'documentsui' in sh('dumpsys window | grep mCurrentFocus'):
  tap(78,350,2)
 time.sleep(9);shot(tag+"result")
pick('viewer/straight.mp4','shot01')
tap(305,700);shot("saved")
tap(100,720,10);shot("replayed")
start()
tap(305,700);shot("persisted")
tap(320,722);shot("confirm")
tap(190,438);shot("keep")
start()
tap(305,700);tap(320,722);tap(257,438);shot("afterdelete")
start()
for name in ['landscape','longclip','repeat']:
 if Path('/tmp/'+name+'.mp4').exists():pick('/tmp/'+name+'.mp4',name)
 start()
(out/"runtime.log").write_text(sh("logcat -d -v brief | grep -Ei 'flutter|fairway|AndroidRuntime|MediaCodec|ExoPlayer|FATAL EXCEPTION|documentsui|picker|FileUri|Permission Denial'"))
