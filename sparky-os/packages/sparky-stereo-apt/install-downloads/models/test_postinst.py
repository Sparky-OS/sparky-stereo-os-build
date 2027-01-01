#!/usr/bin/python3
# Copyright 2026 Daniel Ramos (Capitain Jack), GPL-3.0-or-later.
"""The licence question of a model package through the real debconf: test_postinst.py POSTINST, as root in a disposable package test
container that has sparky-stereo-apt installed. The terms and the files are generated here. A person is a small debconf front end on
the passthrough socket, as the app center's window is; the transfer is a stand-in that puts the fixture's own bytes in place."""
import hashlib,json,os,shutil,socket,subprocess,sys,tempfile,threading,unittest
from pathlib import Path
if os.geteuid()!=0 or not (Path('/.dockerenv').exists() or os.environ.get('MODEL_TEST_ROOT')):raise SystemExit('Run only in a disposable package test container as root')
POSTINST=Path(sys.argv.pop(1)).resolve()
NAME='sp501-own-postinst-fixture';DATA=Path('/usr/share/sparky-install-models');ROOT=Path('/var/lib')/NAME;STATE=Path('/var/lib/sparky-install-models')
HELPER='/usr/lib/sparky-stereo-apt/model-profilectl'
INSTALLED=Path('/var/lib/dpkg/info')/(NAME+'.templates')
LICENCE=DATA/'licences'/(NAME+'.txt');PROFILE=DATA/'profiles'/(NAME+'.json')
TERMS=b'Our own generated fixture terms. No third-party model or acceptance.\n'
BODY=b'our own fixture model';OTHER=b'our own fixture model, second edition'
QUESTION='Accept our own fixture?'
CHANGED='The licence terms or the files of the new version differ from what was accepted, and nobody could be asked.'

class Person(threading.Thread):
    """Answers the consent question and keeps every question it was shown."""
    def __init__(self,path,answer):
        super().__init__(daemon=True);self.answer=answer;self.seen=[];self.text={}
        self.server=socket.socket(socket.AF_UNIX);self.server.bind(path);self.server.listen(4);self.start()
    def run(self):
        while True:
            try:link,_=self.server.accept()
            except OSError:return
            with link,link.makefile('rw',encoding='utf-8') as pipe:
                pending=[]
                for line in pipe:
                    word=line.rstrip('\n').split(' ',2)
                    reply='0'
                    if word[0].upper()=='INPUT':pending.append(word[2])
                    elif word[0].upper()=='DATA':self.text.setdefault(word[1],[]).append(word[2])
                    elif word[0].upper()=='GO':self.seen+=pending;pending=[]
                    elif word[0].upper()=='GET':reply='0 '+(self.answer if word[1].endswith('/consent') else 'true')
                    pipe.write(reply+'\n');pipe.flush()

class Postinst(unittest.TestCase):
    def setUp(self):
        for folder in (PROFILE.parent,LICENCE.parent):folder.mkdir(parents=True,exist_ok=True)
        self.clean();self.work=Path(tempfile.mkdtemp(prefix='sp501-postinst-',dir='/run'))
        self.program=self.work/'postinst';stand_in=self.work/'helper'
        text=POSTINST.read_text();self.assertEqual(text.count('helper='+HELPER),1)
        self.program.write_text(text.replace('helper='+HELPER,'helper='+str(stand_in)));self.program.chmod(0o755)
        stand_in.write_text('#!/bin/sh\nprintf "%s\\n" "$*" >> '+str(self.work/'calls')+'\nif [ "$1" = install ] && [ "${3:-}" = --consented ] && [ -e '+str(self.work/'offer')+' ]; then mkdir -p '+str(ROOT)+'; cp '+str(self.work/'offer')+' '+str(ROOT/'model.bin')+'; mkdir -p '+str(STATE/'receipts')+'; [ -e '+str(STATE/'receipts'/(NAME+'.json'))+' ] || cp '+str(self.work/'owned')+' '+str(STATE/'receipts'/(NAME+'.json'))+'; fi\nexec '+HELPER+' "$@"\n');stand_in.chmod(0o755)
        self.templates('Our own generated fixture terms.')
        # the installer's own claim on the file it places, which the stand-in makes for it
        (self.work/'owned').write_text(json.dumps(dict(root=str(ROOT),files=['model.bin'])))
        self.offer(BODY);self.profile('1');self.want=self.expected_digest()
    def tearDown(self):
        self.clean();shutil.rmtree(self.work)
    def clean(self):
        for path in (PROFILE,LICENCE,INSTALLED,STATE/'receipts'/(NAME+'.json'),STATE/'consents'/(NAME+'.json')):path.unlink(missing_ok=True)
        if ROOT.exists():shutil.rmtree('/var/lib/sp501-own-postinst-fixture')
        # a program outside dpkg registers its questions under the owner 'unknown'
        for owner in (NAME,'unknown'):subprocess.run(['debconf-communicate',owner],input='PURGE\n',text=True,capture_output=True)
    def offer(self,body):
        if body is None:(self.work/'offer').unlink(missing_ok=True)
        else:(self.work/'offer').write_bytes(body)
    def profile(self,version,terms=TERMS,body=BODY):
        LICENCE.write_bytes(terms)
        PROFILE.write_text(json.dumps(dict(id=NAME,package=NAME,title='Our fixture',root=str(ROOT),family='fixture',group=NAME,version=version,consent_required=True,purge_removes_models=True,download_bytes=len(body),
            files=[dict(file='model.bin',url='https://invalid.example/fixture',bytes=len(body),sha256=hashlib.sha256(body).hexdigest())],
            licences=[dict(name='Own fixture',file=LICENCE.name,url='https://invalid.example/terms',sha256=hashlib.sha256(terms).hexdigest())])))
    def templates(self,*parts):
        """The package's own questions: its licence in the given parts, titled as the packages title them, then the consent. A part given as None is not there."""
        notes=''.join('Template: '+NAME+'/licence'+('-%d'%n if n>1 else '')+'\nType: note\nDescription: Our fixture'+(' (%d/%d)'%(n,len(parts)) if len(parts)>1 else '')+'\n '+part+'\n\n' for n,part in enumerate(parts,1) if part is not None)
        (self.work/'postinst.templates').write_text(notes+'Template: '+NAME+'/consent\nType: boolean\nDefault: false\nDescription: '+QUESTION+'\n')
    def configure(self,previous='',answer=None,reconfigure=False,ok=True):
        """answer: what a person says, or None when nobody can answer. Returns the text and the questions shown."""
        shutil.copyfile(self.work/'postinst.templates',INSTALLED)
        (self.work/'calls').write_text('')
        env=dict(os.environ,DPKG_MAINTSCRIPT_PACKAGE=NAME,DEBIAN_FRONTEND='noninteractive',DEBCONF_DEBUG='.',LANGUAGE='en',LC_ALL='C.UTF-8')
        for key in ('DEBCONF_RECONFIGURE','DEBCONF_NONINTERACTIVE_SEEN'):env.pop(key,None)
        if reconfigure:env['DEBCONF_RECONFIGURE']='1'
        person=None
        if answer is not None:
            pipe=self.work/'debconf';pipe.unlink(missing_ok=True);person=Person(str(pipe),answer);env.update(DEBIAN_FRONTEND='passthrough',DEBCONF_PIPE=str(pipe),DEBIAN_PRIORITY='critical')
        result=subprocess.run([str(self.program),'configure']+([previous] if previous else []),env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=60)
        if person:person.server.close();self.shown=person.text
        # what the person reads in apt's output: debconf's own trace holds every sentence too
        self.said='\n'.join(l for l in result.stdout.splitlines() if not l.startswith('debconf ('))
        self.assertNotIn('Unsupported command',result.stdout)
        self.assertEqual(result.returncode==0,ok,result.stdout)
        return result.stdout,[tag.rsplit('/',1)[1] for tag in person.seen] if person else []
    def stored(self):
        out=subprocess.run(['debconf-communicate',NAME],input='GET '+NAME+'/consent\n',text=True,capture_output=True).stdout
        return out.split()[1] if out.startswith('0 ') else None
    def accepted(self):
        text,asked=self.configure(answer='true');self.assertEqual(asked,['licence','consent']);self.assertEqual((ROOT/'model.bin').read_bytes(),BODY);self.offer(None)
    def record(self):return json.loads((STATE/'consents'/(NAME+'.json')).read_text())

    def expected_digest(self):
        p=json.loads(PROFILE.read_text())
        subject=dict(notes=p.get('licence_notes',{}),
                     licences=[[x['name'],x['url'],hashlib.sha256((DATA/'licences'/x['file']).read_bytes()).hexdigest()] for x in p['licences']],
                     files=[[x[k] for k in ('file','url','bytes','sha256')] for x in p['files']])
        return hashlib.sha256(json.dumps(subject,sort_keys=True).encode()).hexdigest()

    def prepare(self,digest='',yes=True):
        lines=(f'{NAME} {NAME}/consent boolean true\n' if yes else '')
        if digest:lines+=f'{NAME} {NAME}/consent-terms string {digest}\n'
        subprocess.run(['debconf-set-selections'],input=lines,text=True,check=True)

    def digest(self,language='en'):
        return subprocess.check_output([HELPER,'digest',NAME],env=dict(os.environ,LANGUAGE=language),text=True).strip()

    def changed_field(self,section,key,value):
        before=self.digest()
        p=json.loads(PROFILE.read_text())
        p[section][0][key]=value
        p['download_bytes']=sum(f['bytes'] for f in p['files'])
        PROFILE.write_text(json.dumps(p))
        self.assertNotEqual(self.digest(),before)

    def test_digest_includes_each_translation_of_the_note(self):
        p=json.loads(PROFILE.read_text())
        p['licence_notes']={'en':'Read this','fr':'Lisez ceci'}
        PROFILE.write_text(json.dumps(p))
        before=self.digest()
        p['licence_notes']['fr']='Autre texte'
        PROFILE.write_text(json.dumps(p))
        self.assertNotEqual(self.digest(),before)

    def test_digest_includes_licence_name(self):
        self.changed_field('licences','name','Another licence')

    def test_digest_includes_licence_address(self):
        self.changed_field('licences','url','https://invalid.example/notice')

    def test_digest_includes_licence_text(self):
        before=self.digest()
        self.profile('1',b'Other licence text.')
        self.assertNotEqual(self.digest(),before)

    def test_digest_includes_file_name(self):
        self.changed_field('files','file','different.bin')

    def test_digest_includes_file_address(self):
        self.changed_field('files','url','https://invalid.example/other')

    def test_digest_includes_file_size(self):
        self.changed_field('files','bytes',len(BODY)+1)

    def test_digest_includes_file_sum(self):
        self.changed_field('files','sha256','f'*64)

    def test_digest_independent_of_language(self):
        p=json.loads(PROFILE.read_text())
        p['licence_notes']={'en':'Terms','fr':'Conditions'}
        PROFILE.write_text(json.dumps(p))
        self.assertEqual(self.digest('en'),self.digest('fr'))

    def test_digest_independent_of_title_version_and_order(self):
        p=json.loads(PROFILE.read_text())
        p['licences'].append(dict(p['licences'][0],name='Second'))
        p['files'].append(dict(p['files'][0],file='extra.bin'))
        p['download_bytes']*=2
        PROFILE.write_text(json.dumps(p))
        before=self.digest()
        p.update(version='2',title='New title')
        p['files'].reverse()
        p['licences'].reverse()
        PROFILE.write_text(json.dumps(p))
        self.assertEqual(self.digest(),before)

    def test_receipt_yes_with_changed_terms_is_not_a_prepared_answer(self):
        self.earlier()
        self.profile('2')
        self.configure('1')
        self.assertEqual(self.stored(),'true')
        self.profile('3',b'New terms.')
        self.configure('2')
        self.assertNotIn('prepared',self.said)
        self.assertIn(CHANGED,self.said)

    def test_earlier_receipt_without_a_record_and_changed_terms(self):
        self.earlier()
        self.prepare()
        self.profile('2',b'New terms.')
        self.configure('1')
        self.assertIn(CHANGED,self.said)
        self.assertNotIn('prepared',self.said)

    def test_earlier_yes_and_changed_terms(self):
        self.accepted()
        self.profile('2',b'Changed.')
        self.configure('1')
        self.assertNotIn('prepared',self.said)
        self.assertIn(CHANGED,self.said)
        self.assertIn('refused',self.record())
        self.configure('2')
        self.assertIn('Nobody could be asked',self.said)
        self.assertNotIn('prepared',self.said)

    def test_terms_without_yes(self):
        self.prepare(self.digest(),yes=False)
        self.configure(ok=False)
        self.assertIn('A licence digest was supplied without a yes.',self.said)
        self.assertNotIn('prepared yes',self.said)
        self.assertIn('sparky-install-models terms '+NAME,self.said)
        self.assertFalse(ROOT.exists())

    def test_missing_answer_has_both_ways_forward(self):
        self.configure(ok=False)
        self.assertIn('Nobody could be asked to accept the licence terms.',self.said.splitlines())
        for instruction in ('dpkg-reconfigure '+NAME,'dpkg --configure '+NAME,'sparky-install-models terms '+NAME,
                            NAME+'/consent boolean true',NAME+'/consent-terms string','sparky-install-models digest '+NAME):
            self.assertIn(instruction,self.said)

    def test_unattended_reconfigure_of_a_matching_pair(self):
        self.accepted()
        self.prepare(self.digest())
        self.configure('1',reconfigure=True)
        self.assertIn('Used the prepared yes',self.said)
        self.assertEqual(self.record()['accepted']['digest'],self.digest())

    def test_person_can_override_pair_at_reconfigure(self):
        self.accepted()
        self.prepare(self.digest())
        _,asked=self.configure('1',answer='false',reconfigure=True)
        self.assertEqual(asked,['licence','consent','kept'])
        self.assertIn('refused',self.record())

    def test_unattended_reconfigure_with_no_new_answer(self):
        self.accepted()
        record=self.record()
        self.configure('1',reconfigure=True)
        self.assertEqual(self.record(),record)
        self.assertNotIn('prepared',self.said)
        self.profile('2',b'Changed.')
        self.configure('1',reconfigure=True)
        self.assertIn(CHANGED,self.said)
        self.assertIn('refused',self.record())

    def test_unattended_reconfigure_with_wrong_terms(self):
        self.accepted()
        self.profile('2',b'Changed.')
        self.prepare('f'*64)
        self.configure('1',reconfigure=True)
        self.assertIn('names different licence terms',self.said)
        self.assertIn('refused',self.record())

    def test_prepared_yes_after_a_refusal(self):
        self.accepted()
        self.profile('2',b'Changed.')
        self.configure('1',answer='false')
        self.assertIn('refused',self.record())
        self.prepare(self.digest())
        self.configure('2')
        self.assertIn('Used the prepared yes',self.said)
        self.assertNotIn('refused',self.record())

    def test_unattended_reconfigure_after_refusal(self):
        self.accepted()
        self.configure('1',answer='false',reconfigure=True)
        before=self.record()
        self.configure('1',reconfigure=True)
        self.assertEqual(self.record(),before)
        self.assertNotIn('prepared yes',self.said)
        self.prepare(self.digest())
        self.configure('1',reconfigure=True)
        self.assertIn('Used the prepared yes',self.said)
        self.assertNotIn('refused',self.record())

    def test_extra_blank_line_does_not_hide_a_second_note(self):
        self.templates('First.','Second.')
        f=self.work/'postinst.templates'
        f.write_text(f.read_text().replace(' (1/2)','').replace('\n\n','\n\n\n'))
        _,asked=self.configure(answer='false',ok=False)
        self.assertEqual(asked,[])
        self.assertIn(NAME+'/licence.',self.said)

    def test_duplicate_note_names_the_duplicate(self):
        self.templates('First.','Second.')
        f=self.work/'postinst.templates'
        a,b,c=f.read_text().split('\n\n')
        f.write_text('\n\n'.join((a,b,b,c)))
        _,asked=self.configure(answer='false',ok=False)
        self.assertEqual(asked,[])
        self.assertIn(NAME+'/licence-2.',self.said)

    def test_crlf_stops_before_debconf_reads_the_file(self):
        f=self.work/'postinst.templates'
        f.write_bytes(f.read_bytes().replace(b'\n',b'\r\n'))
        _,asked=self.configure(answer='false',ok=False)
        self.assertEqual(asked,[])
        self.assertIn(NAME+'/licence.',self.said)

    def test_other_files_or_another_translation_are_told_as_what_they_are(self):
        self.accepted()
        for what in ('file','note'):
            with self.subTest(what=what):
                p=json.loads(PROFILE.read_text());p['licence_notes']={'en':'Terms','fr':'Conditions'};PROFILE.write_text(json.dumps(p))
                self.prepare(self.digest());self.configure('1');self.prepare('');subprocess.run(['debconf-set-selections'],input=f'{NAME} {NAME}/consent-terms string \n',text=True,check=True)
                if what=='file':p['files'][0]['sha256']='f'*64
                else:p['licence_notes']['fr']='Autres conditions'
                PROFILE.write_text(json.dumps(p));self.configure('2')
                self.assertIn(CHANGED,self.said.splitlines());self.assertIn('Our fixture: the licence terms of the new version were not accepted, so the installed model stays as it is.',self.said.splitlines())
                self.assertEqual((ROOT/'model.bin').read_bytes(),BODY)
                self.profile('1')

    def test_unattended_reconfigure_with_a_recorded_yes_repairs_the_files(self):
        self.accepted();record=self.record()
        for damage in (lambda f:f.write_bytes(b'damaged'),lambda f:f.unlink()):
            damage(ROOT/'model.bin');self.offer(BODY)
            self.configure('1',reconfigure=True)
            self.assertEqual((ROOT/'model.bin').read_bytes(),BODY);self.assertEqual(self.record(),record);self.assertEqual(self.stored(),'true')
        (ROOT/'model.bin').write_bytes(b'damaged');self.offer(None)
        self.configure('1',reconfigure=True,ok=False)
        self.assertIn('Model installation failed',self.said);self.assertEqual(self.record(),record)

    def test_unattended_reconfigure_tells_a_digest_that_is_not_used(self):
        self.accepted();record=self.record();self.prepare('f'*64)
        self.configure('1',reconfigure=True)
        self.assertIn('The prepared yes was not used because it names different licence terms.',self.said.splitlines());self.assertEqual(self.record(),record);self.assertEqual(self.stored(),'true')
        (ROOT/'model.bin').write_bytes(b'damaged');self.offer(BODY)
        self.configure('1',reconfigure=True)
        self.assertIn('names different licence terms',self.said);self.assertEqual((ROOT/'model.bin').read_bytes(),BODY);self.assertEqual(self.record(),record)

    def test_unattended_reconfigure_with_a_recorded_yes_and_a_stored_no(self):
        """debconf's answer was set to no after the acceptance: a whole model is left alone, and a missing one is not fetched."""
        self.accepted();record=self.record();no=lambda:subprocess.run(['debconf-set-selections'],input=f'{NAME} {NAME}/consent boolean false\n',text=True,check=True)
        no();self.configure('1',reconfigure=True);self.assertEqual(self.record(),record);self.assertNotIn('asked',self.said)
        self.prepare(self.digest(),yes=False);self.configure('1',reconfigure=True)
        self.assertIn('A licence digest was supplied without a yes.',self.said.splitlines());self.assertEqual(self.record(),record)
        subprocess.run(['debconf-set-selections'],input=f'{NAME} {NAME}/consent-terms string \n',text=True,check=True)
        (ROOT/'model.bin').unlink();self.configure('1',reconfigure=True,ok=False)
        self.assertIn('Nobody could be asked to accept the licence terms.',self.said.splitlines());self.assertIn('dpkg-reconfigure '+NAME,self.said.splitlines());self.assertEqual(self.record(),record)

    def test_the_way_named_in_a_reconfigure_is_a_reconfigure(self):
        self.accepted();self.profile('2',b'Changed.');self.configure('1')
        self.assertIn('apt-get install --reinstall '+NAME,self.said.splitlines())
        for whole in (True,False):
            with self.subTest(whole=whole):
                if not whole:(ROOT/'model.bin').unlink()
                self.configure('2',reconfigure=True,ok=whole)
                self.assertIn('After setting both entries, configure the package again as root with\ndpkg-reconfigure '+NAME,self.said)
                for command in ('dpkg --configure ','apt-get install --reinstall '):self.assertNotIn(command+NAME,self.said.splitlines())
        self.offer(BODY);self.prepare(self.digest());self.configure('2',reconfigure=True)
        self.assertEqual(self.record()['accepted']['digest'],self.digest());self.assertNotIn('refused',self.record());self.assertTrue((ROOT/'model.bin').exists())

    def debconf_count(self,data):
        """What debconf's own reader makes of the file: the number of licence notes, or None where it refuses it. Nothing is kept in its database."""
        f=self.work/'read.templates';f.write_bytes(data)
        r=subprocess.run(['perl','-MDebconf::Db','-MDebconf::Template','-e','Debconf::Db->load; my @t=eval { Debconf::Template->load($ARGV[0],"unknown") }; if ($@) { print "refused"; exit } print scalar grep { $_->template =~ m{^\Q$ARGV[1]\E/licence} } @t',str(f),NAME],text=True,capture_output=True)
        self.assertEqual(r.returncode,0,r.stderr);return None if r.stdout=='refused' else int(r.stdout)

    def test_the_templates_are_read_as_debconf_reads_them(self):
        self.templates('First.','Second.');a,b,c=(self.work/'postinst.templates').read_text().rstrip('\n').split('\n\n')
        bare=a.replace(' (1/2)','');swap=lambda s:'\n'.join((s.split('\n')[1],s.split('\n')[0],*s.split('\n')[2:]));join=lambda *s:'\n\n'.join(s)+'\n'
        path=str(INSTALLED);part=NAME+'/licence'
        forms={'as written':(join(a,b,c),2),'no space after the colon':(join(a,b.replace('Template: ','Template:'),c),2),'lower case':(join(a,b.replace('Template','template'),c),2),
               'another field first':(join(a,swap(b),c),2),'a space after the name':(join(a,b.replace('/licence-2','/licence-2 '),c),2),'two blank lines':(a+'\n\n\n'+b+'\n\n'+c+'\n',2),'one blank line at the end':(join(a,b,c)+'\n',2),
               'empty lines first':('\n'+join(a,b,c),2),'Type without a space':(join(a.replace('Type: ','Type:'),b.replace('Type: ','TYPE:\t'),c),2),'an unknown field':(join(a,b+'\nOwner: nobody',c),2)}
        for name,form in (('no space',b.replace('Template: ','Template:')),('lower case',b.replace('Template','template')),('another field first',swap(b)),('a space after the name',b.replace('/licence-2','/licence-2 '))):forms['no count, '+name]=(join(bare,form,c),part)
        forms.update({'three blank lines':(a+'\n\n\n\n'+b+'\n\n'+c+'\n',path+' #2'),'two blank lines at the end':(join(a,b,c)+'\n\n',path+' #4'),'two empty lines first':('\n\n'+join(a,b,c),path+' #1'),
                      'a line of one space between':(bare+'\n \n'+b+'\n\n'+c+'\n',part),'a field twice':(join(a,b+'\nType: note',c),part+'-2'),'text before a field':(join('x\n'+a,b,c),part),
                      'no name':(join(a,b,c.split('\n',1)[1]),path+' #3'),'a question without a name first':(join('Type: boolean',a,b,c),path+' #1'),'a mark of byte order':('\ufeff'+join(a,b,c),part),'a fault in the question':(join(a,b,c+'\nxx'),path+' #3')})
        for name,(text,want) in forms.items():
            with self.subTest(form=name):
                data=text.encode();INSTALLED.write_bytes(data);r=subprocess.run([HELPER,'parts',NAME],text=True,capture_output=True);debconf=self.debconf_count(data)
                if isinstance(want,int):self.assertEqual((r.returncode,r.stdout.strip(),debconf),(0,str(want),want),r.stderr)
                else:
                    self.assertNotEqual(r.returncode,0,r.stdout);self.assertIn('Model installation failed: '+want+'. ',r.stderr)
                    self.assertEqual(debconf,2 if name.startswith('no count') else None)
        (self.work/'postinst.templates').write_text(forms['no count, lower case'][0]);_,asked=self.configure(answer='true',ok=False);self.assertEqual(asked,[]);self.assertFalse(ROOT.exists())

    def test_digest_before_install(self):
        dest=self.work/'data'
        for item in (PROFILE,LICENCE):
            path=dest/item.relative_to(DATA);path.parent.mkdir(parents=True,exist_ok=True);item.rename(path)
        result=subprocess.run([HELPER,'digest',NAME,'--data-dir',str(dest)],text=True,capture_output=True)
        self.assertEqual(result.returncode,0,result.stderr)
        self.assertEqual(result.stdout,self.want+'\n')

    def test_prepared_yes_before_first_configure(self):
        self.prepare(self.want)
        self.configure()
        self.assertIn(f'Used the prepared yes for {NAME} with licence digest {self.want}.',self.said)
        self.assertEqual(self.record()['accepted']['digest'],self.want)
        self.assertEqual(self.stored(),'true')
        self.assertEqual((ROOT/'model.bin').read_bytes(),BODY)

    def test_prepared_yes_at_a_terminal(self):
        self.prepare(self.want)
        _,asked=self.configure(answer='false')
        self.assertEqual(asked,[])
        self.assertIn(self.want,self.said)

    def test_prepared_yes_for_new_terms(self):
        self.accepted();self.profile('2',b'Changed licence.\n')
        digest=self.expected_digest();self.prepare(digest)
        self.configure('1')
        self.assertIn(digest,self.said)
        self.assertEqual(self.record()['accepted']['digest'],digest)

    def test_unused_yes_survives_and_can_be_completed(self):
        for digest,reason in [('', 'does not name the licence terms'),('a'*64,'names different licence terms')]:
            with self.subTest(reason=reason):
                self.clean();self.profile('1');self.prepare(digest)
                self.configure(ok=False)
                self.assertEqual(self.stored(),'true')
                self.assertFalse(ROOT.exists())
                self.assertFalse((STATE/'consents'/(NAME+'.json')).exists())
                line=next(l for l in self.said.splitlines() if 'The prepared yes was not used' in l)
                self.assertIn(reason,line)
                self.assertNotIn('dpkg-reconfigure',line)
                for part in ('dpkg-reconfigure '+NAME,NAME+'/consent-terms','sparky-install-models digest '+NAME):
                    self.assertIn(part,self.said)
                self.prepare(self.want,yes=False);self.configure()
                self.assertEqual(self.record()['accepted']['digest'],self.want)

    def test_wrong_terms_keep_an_earlier_model_and_allow_retry(self):
        self.accepted();self.profile('2',b'Other terms.\n')
        self.prepare(self.want);self.configure('1')
        self.assertEqual(self.stored(),'true')
        self.assertIn('names different licence terms',self.said)
        self.assertEqual((ROOT/'model.bin').read_bytes(),BODY)
        self.assertEqual(self.record()['accepted']['digest'],self.want)
        digest=self.expected_digest();self.prepare(digest,yes=False);self.configure('2')
        self.assertEqual(self.record()['accepted']['digest'],digest)

    def test_malformed_count_stops_before_consent(self):
        for title in ('',' (1/0)',' (1/one)',' (1/1)',' (1/-2)'):
            with self.subTest(title=title):
                self.templates('First.','Second.')
                f=self.work/'postinst.templates'
                f.write_text(f.read_text().replace(' (1/2)',title))
                _,asked=self.configure(answer='false',ok=False)
                self.assertEqual(asked,[])
                self.assertIn('Model installation failed: '+NAME+'/licence.',self.said)

    def test_old_part_with_same_count_is_missing(self):
        self.templates('Old first.','Old second.');self.configure(answer='false',ok=False)
        self.templates('New first.',None)
        _,asked=self.configure(answer='false',ok=False)
        self.assertEqual(asked,[])
        self.assertIn(NAME+'/licence-2',self.said)

    def test_reversed_parts_stop_before_consent(self):
        self.templates('First.','Second.')
        f=self.work/'postinst.templates'
        a,b,c=f.read_text().split('\n\n')
        f.write_text('\n\n'.join((b,a,c)))
        _,asked=self.configure(answer='false',ok=False)
        self.assertEqual(asked,[])
        self.assertIn(NAME+'/licence',self.said)

    def test_missing_part_stops_even_with_prepared_terms(self):
        self.templates('Old first.','Old second.');self.configure(answer='false',ok=False)
        self.prepare(self.want);self.templates('First.',None)
        self.configure(ok=False)
        self.assertIn(NAME+'/licence-2',self.said)
        self.assertEqual(self.stored(),'true')
        self.assertFalse(ROOT.exists())

    def test_first_install_with_nobody_to_answer(self):
        text,_=self.configure(ok=False);self.assertIn('Licence not accepted; no models were downloaded.',text);self.assertFalse(ROOT.exists());self.assertFalse((STATE/'consents'/(NAME+'.json')).exists())
    def test_first_install_declined_then_tried_again(self):
        for _ in range(2):
            text,asked=self.configure(answer='false',ok=False);self.assertEqual(asked,['licence','consent']);self.assertIn('Licence not accepted; no models were downloaded.',text);self.assertFalse(ROOT.exists())
    def test_first_install_accepted(self):
        self.accepted();self.assertEqual(self.stored(),'true');self.assertEqual(self.record()['accepted']['files'][0][0],'model.bin')
    def test_a_licence_in_parts_is_asked_whole_before_the_question(self):
        self.templates('First part of our terms.','   Second part of our terms.','Third part of our terms.')
        for _ in range(2):
            text,asked=self.configure(answer='false',ok=False);self.assertEqual(asked,['licence','licence-2','licence-3','consent'])
            for tag,word in (('licence','First'),('licence-2','Second'),('licence-3','Third')):self.assertIn(word+' part of our terms.',' '.join(self.shown[NAME+'/'+tag]))
        text,asked=self.configure(answer='true');self.assertEqual(asked,['licence','licence-2','licence-3','consent']);self.assertEqual(self.stored(),'true')
    def test_a_part_of_the_licence_missing_stops_before_the_question(self):
        for parts,missing in (((None,'Second part.','Third part.'),'licence'),(('First part.',None,'Third part.'),'licence-2'),(('First part.','Second part.',None),'licence-3'),((None,),'licence')):
            with self.subTest(missing=missing,parts=len(parts)):
                self.clean();self.offer(BODY);self.profile('1');self.templates(*parts)
                text,asked=self.configure(answer='true',ok=False);self.assertEqual(asked,[]);self.assertIn('Model installation failed: '+NAME+'/'+missing+'. Check the licence',self.said)
                self.assertNotEqual(self.stored(),'true');self.assertFalse(ROOT.exists());self.assertFalse((STATE/'consents'/(NAME+'.json')).exists())
    def test_the_parts_of_an_earlier_longer_licence_are_not_asked(self):
        self.templates('Old first.','Old second.','Old third.');self.configure(answer='false',ok=False)
        for parts,tags in ((('New first.','New second.'),['licence','licence-2','consent']),(('New alone.',),['licence','consent'])):
            with self.subTest(parts=len(parts)):
                self.templates(*parts);text,asked=self.configure(answer='false',ok=False);self.assertEqual(asked,tags);self.assertNotIn('Old ',str(self.shown))
    def test_a_part_left_by_an_earlier_licence_does_not_stand_in(self):
        self.templates('Old first.','Old second.','Old third.');self.configure(answer='false',ok=False)
        self.templates('New first.',None);text,asked=self.configure(answer='true',ok=False);self.assertEqual(asked,[]);self.assertIn(NAME+'/licence-2',self.said)
    def test_a_yes_with_no_record_asks_once(self):
        """Put there by hand, or left by a package from before the record whose program was purged."""
        for reply,ok in (('false',False),('true',True)):
            with self.subTest(reply=reply):
                subprocess.run(['debconf-set-selections'],input='%s %s/consent boolean true\n'%(NAME,NAME),text=True,check=True)
                text,asked=self.configure(answer=reply,ok=ok);self.assertEqual(asked,['licence','consent']);self.assertEqual(self.stored(),reply);self.assertEqual((ROOT/'model.bin').exists(),ok)
        self.profile('2');text,asked=self.configure('1',answer='false');self.assertEqual(asked,[])
    def test_a_yes_with_no_record_and_nobody_to_answer_accepts_nothing(self):
        subprocess.run(['debconf-set-selections'],input='%s %s/consent boolean true\n'%(NAME,NAME),text=True,check=True)
        self.configure(ok=False);self.assertFalse(ROOT.exists());self.assertFalse((STATE/'consents'/(NAME+'.json')).exists())
    def test_update_with_the_same_terms_asks_nothing(self):
        self.accepted();self.profile('2')
        text,asked=self.configure('1',answer='false');self.assertEqual(asked,[]);self.assertIn('nothing to download',text);self.assertNotIn('Our own generated fixture terms',text);self.assertNotIn('metered',text);self.assertEqual(self.stored(),'true')
    def test_update_with_the_same_terms_and_nobody_to_answer(self):
        self.accepted();self.profile('2');self.configure('1');self.assertEqual((ROOT/'model.bin').read_bytes(),BODY)
        self.profile('3');self.configure('2')
    def test_other_terms_ask_and_a_refusal_keeps_the_model(self):
        self.accepted();self.profile('2',b'Other fixture terms.\n')
        text,asked=self.configure('1',answer='false');self.assertEqual(asked[:2],['licence','consent']);self.assertEqual(asked[2:],['kept'])
        for part in ('the licence terms of the new version were not accepted','stays as it is','sudo dpkg-reconfigure '+NAME):
            self.assertNotIn(part,self.said);self.assertIn(part,' '.join(' '.join(v) for k,v in self.shown.items() if k.endswith('/kept')))
        self.assertEqual((ROOT/'model.bin').read_bytes(),BODY);self.assertEqual(self.stored(),'false')
        self.prepare()  # a yes alone cannot undo the recorded refusal
        self.profile('3',b'Other fixture terms.\n');text,asked=self.configure('2',answer='true');self.assertEqual(asked,['licence','consent']);self.assertNotIn('refused',self.record())
    def test_other_terms_with_nobody_to_answer_keep_the_model(self):
        self.accepted();self.profile('2',b'Other fixture terms.\n')
        text,_=self.configure('1');self.assertEqual(self.said.count('the licence terms of the new version were not accepted'),1);self.assertEqual((ROOT/'model.bin').read_bytes(),BODY)
    def test_other_files_ask(self):
        self.accepted();self.profile('2',body=OTHER);self.offer(OTHER)
        text,asked=self.configure('1',answer='true');self.assertEqual(asked,['licence','consent']);self.assertEqual((ROOT/'model.bin').read_bytes(),OTHER)
    def test_other_files_refused_keep_the_earlier_ones(self):
        self.accepted();self.profile('2',body=OTHER);text,asked=self.configure('1',answer='false');self.assertEqual(asked,['licence','consent','kept']);self.assertEqual((ROOT/'model.bin').read_bytes(),BODY)
    def test_a_refusal_with_a_damaged_model_stops(self):
        self.accepted();(ROOT/'model.bin').write_bytes(b'damaged');self.profile('2',b'Other fixture terms.\n');text,asked=self.configure('1',answer='false',ok=False);self.assertIn('Licence not accepted',text)
    def test_reconfigure_asks_and_a_refusal_keeps_the_model(self):
        self.accepted();text,asked=self.configure('1',answer='false',reconfigure=True);self.assertEqual(asked,['licence','consent','kept']);self.assertNotIn('not accepted',self.said);self.assertIn('the licence terms were not accepted this time',str(self.shown))
        text,asked=self.configure('1',answer='true');self.assertEqual(asked,['licence','consent'])
    def test_reconfigure_with_nobody_to_answer_keeps_the_yes(self):
        self.accepted();self.configure('1',reconfigure=True);self.assertEqual(self.stored(),'true')
    def earlier(self,version='1'):
        """An installation accepted before consent was recorded: a receipt over the whole profile, the answer reset by a later attempt."""
        self.accepted();(STATE/'consents'/(NAME+'.json')).unlink(missing_ok=True)
        subprocess.run(['debconf-communicate',NAME],input='SET '+NAME+'/consent false\n',text=True,capture_output=True)
    def test_an_installation_from_before_the_record_counts(self):
        self.earlier();self.profile('2');text,asked=self.configure('1',answer='false');self.assertEqual(asked,[]);self.assertEqual(self.stored(),'true');self.assertTrue(self.record()['accepted'])
    def test_an_earlier_installation_with_other_terms_asks(self):
        self.earlier();self.profile('2',b'Other fixture terms.\n');text,asked=self.configure('1',answer='false');self.assertEqual(asked,['licence','consent','kept'])
    def test_damaged_file_does_not_mean_new_terms(self):
        self.earlier()
        self.prepare()
        (ROOT/'model.bin').write_bytes(b'damaged')
        self.configure('1',ok=False)
        self.assertIn('Nobody could be asked',self.said)
        self.assertNotIn('differ from',self.said)
        self.assertNotIn('prepared yes',self.said)

    def test_an_earlier_installation_with_a_damaged_file_asks(self):
        self.earlier();(ROOT/'model.bin').write_bytes(b'damaged');self.profile('2');text,asked=self.configure('1',answer='false',ok=False);self.assertEqual(asked[:2],['licence','consent'])
    def test_an_earlier_receipt_of_another_version_asks(self):
        self.earlier();self.profile('3');text,asked=self.configure('2',answer='false');self.assertEqual(asked[:2],['licence','consent'])
    def test_a_failed_download_is_tried_again_without_asking(self):
        self.offer(None);text,asked=self.configure(answer='true',ok=False);self.assertEqual(asked,['licence','consent']);self.assertIn('Model installation failed',text)
        self.offer(BODY);text,asked=self.configure(answer='false');self.assertEqual(asked,[]);self.assertTrue((ROOT/'model.bin').exists())
    def test_a_purge_forgets_the_consent(self):
        self.accepted();subprocess.run([HELPER,'purge',NAME],check=True,capture_output=True);self.assertFalse((STATE/'consents'/(NAME+'.json')).exists());self.assertFalse((ROOT/'model.bin').exists())

if __name__=='__main__':
    result=unittest.main(verbosity=2,exit=False).result
    print('VERDICT',result.testsRun,'cases,',len(result.failures)+len(result.errors),'red');sys.exit(not result.wasSuccessful())
