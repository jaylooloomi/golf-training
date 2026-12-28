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
path='/storage/emulated/0/Download/FairwayTest.mp4'
adb('push','viewer/straight.mp4',path)
print(sh("content call --uri content://media --method scan_file --arg "+path+" || true"))
print(sh("am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://"+path))
time.sleep(7)
print(sh("content query --uri content://media/external/file --projection _display_name:_id:_size:duration:is_pending | grep Fairway || true"))
def picker():
 return pkg not in sh("dumpsys window | grep mCurrentFocus")
for pos,label in [(722,'files'),(668,'gallery')]:
 start()
 tap(138,700);tap(100,pos,3);shot(label+'picker')
 if not choose('FairwayTest',label+'recent'):
  tap(26,55);choose('Downloads',label+'drawer')
  shot(label+'dir')
  choose('FairwayTest',label+'list')
 time.sleep(2)
 shot(label+'selected')
 if picker():
  sh("input tap 88 350; input tap 88 350")
  time.sleep(2)
  shot(label+'double')
 if picker():
  sh("input keyevent 20 20 20 20 20")
  time.sleep(1)
  shot(label+'keys')
  sh("input keyevent 66")
  time.sleep(2)
 if picker():
  sh("input swipe 90 345 90 345 1100")
  time.sleep(1)
  shot(label+'long')
  choose("Open",label+"open")
 for delay in [10,20,30]:
  time.sleep(delay);shot(label+"import"+str(delay))
 (out/(label+"codec.log")).write_text(sh("logcat -d -v brief | grep -Ei 'flutter|MediaCodec|CCodec|VideoDecoder|PlaybackException|ANR in|FATAL EXCEPTION'"))
 (out/(label+'.log')).write_text(sh("logcat -d -v brief |grep -Ei 'documen|fairway|FATAL EXCEPTION|FairwayTest|FileUtils|SecurityException|picker|downloadprovider|Permission Denial'"))
 if picker():back()
