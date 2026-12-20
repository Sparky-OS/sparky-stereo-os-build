# SPDX-License-Identifier: GPL-3.0-or-later
import os,runpy,socket,ssl,select
from pathlib import Path
p=runpy.run_path('/scripts/panel.py')
def reusable(port):
    s=socket.socket()
    s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
    s.bind((p["ADDRESS"],port))
    s.listen(1)
    s.settimeout(20)
    return s
p["listener"]=reusable
Path('phone.pem').write_bytes(Path('/guest/phone.pem').read_bytes())
p['prepare_replica'](generate=False)
root=Path.home()/'.config/kdeconnect'
root.mkdir(exist_ok=True)
for fn in ('certificate.pem','privateKey.pem'):
    (root/fn).write_bytes((Path('/guest')/fn).read_bytes())
if os.getenv("RIG_FAILURE") == "stranger":
    p['certificate'](root/'certificate.pem',root/'privateKey.pem','stranger')
pem=Path('phone.pem').read_text()
(root/'trusted_devices').write_text('[test]\nname=Test headset\ncertificate="@ByteArray('+pem.replace('\n','\\n')+')"\n')
with p['listener'](12299) as http,p['listener'](12300) as ctl:
    Path('prepared').touch()
    for attempt in range(int(os.environ.get("PROBES","1"))):
        print("Probe",attempt+1)
        with http.accept()[0] as conn:p['describe'](conn,p['panel_id']())
        with ctl.accept()[0] as a,socket.create_connection(('127.0.0.1',12302)) as b:
            while True:
                ready=select.select([a,b],[],[],18)[0]
                if not ready:break
                for c in ready:
                    d=c.recv(65536)
                    if not d: break
                    (b if c==a else a).sendall(d)
                if not d:break
