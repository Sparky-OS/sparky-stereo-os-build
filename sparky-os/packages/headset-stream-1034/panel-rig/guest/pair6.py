# SPDX-License-Identifier: GPL-3.0-or-later
import subprocess as sp, base64, re, ssl, os, time, pathlib
os.chdir("/work")
pkg="org.kde.kdeconnect_tp.debug"
def adb(*args, data=None):
    return sp.check_output(["/sdk/platform-tools/adb","-s","emulator-5580",*args],input=data,timeout=12)
if adb("shell","getprop","ro.kernel.qemu").strip() != b"1": raise SystemExit("Disposable emulator only")
if not pathlib.Path("certificate.pem").exists():
    sp.run(["openssl","req","-x509","-newkey","rsa:2048","-nodes","-keyout","privateKey.pem","-out","certificate.pem","-subj","/CN=fixture","-days","1"],check=True,stderr=sp.DEVNULL)
    cert=base64.b64encode(ssl.PEM_cert_to_DER_cert(pathlib.Path("certificate.pem").read_text())).decode()
    adb('shell','am','force-stop',pkg)
    # Disposable guest only. Seed a synthetic pair, never a personal device.
    for file,entry in [('trusted_devices','<boolean name="fixture" value="true" />'),('fixture','<string name="certificate">'+cert+'</string>')]:
        xml=('<map>'+entry+'</map>').encode()
        adb("shell","run-as",pkg,"sh","-c","'cat > shared_prefs/"+file+".xml'",data=xml)
    adb('shell','am','start','-W','-n',pkg+'/org.kde.kdeconnect.plugins.remotedesktop.headset.StandaloneHeadsetActivity')
def ports():
    return set(re.findall(rb'\s[0-9A-F]{32}:([A-F0-9]{4})\s\S+\s0A ',adb('shell','run-as',pkg,'cat','/proc/net/tcp6')))
import xml.etree.ElementTree as ET
assert b'dumped to:' in adb('shell','uiautomator','dump','/data/local/tmp/row.xml')
ui=ET.fromstring(adb("exec-out","cat","/data/local/tmp/row.xml"))
button=next(n for n in ui.iter('node') if n.get("text","").upper()=="GET READY FOR THROW")
before={b'C000'}
if button.get('enabled')=='true':
    before |= ports()
    x,y,x1,y1=map(int,re.findall(r'\d+',button.get("bounds")))
    adb("shell","input","tap",str((x+x1)//2),str((y+y1)//2))
for _ in range(20):
    new=ports()-before
    if new:break
    time.sleep(.3)
print("New emulated listeners",len(new))
import socket
for port in new:
    sp.run(["/sdk/platform-tools/adb","-s","emulator-5580","emu","redir","del","tcp:12301"],capture_output=True,timeout=4)
    result=adb("forward","tcp:12302","tcp:"+str(int(port,16)))
    try:
        ctx=ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
        ctx.check_hostname=False
        ctx.verify_mode=ssl.CERT_NONE
        ctx.load_cert_chain("certificate.pem","privateKey.pem")
        with ctx.wrap_socket(socket.create_connection(("127.0.0.1",12302),timeout=3)) as c:
            der=c.getpeercert(True)
            assert b'"panel"' in c.recv(8192)
            pathlib.Path("phone.pem").write_text(ssl.DER_cert_to_PEM_cert(der))
            print("PASS emulator control over isolated adb forward with fixture PC")
            break
    except (OSError,AssertionError) as e:
        print(type(e).__name__)
else:raise SystemExit("No TLS listener")
