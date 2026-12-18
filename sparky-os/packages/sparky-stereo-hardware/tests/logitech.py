#!/usr/bin/python3
"""Logitech offers are visible choices; detection alone installs no program."""
from pathlib import Path
import subprocess,sys,tempfile,unittest
HERE=Path(__file__).resolve().parents[1]
BASE={'laptop':'1\n','cpuinfo':'vendor_id : AuthenticAMD\n','firmware-packages':'','lspci':'','lsusb':'','hid-uevents':'','input-properties':'','architecture':'amd64\n'}
class Offers(unittest.TestCase):
    def plan(self,changes):
        with tempfile.TemporaryDirectory() as folder:
            for name,value in (BASE|changes).items():(Path(folder)/name).write_text(value)
            return subprocess.run([sys.executable,str(HERE/'lib/detect.py'),folder,str(HERE/'share')],capture_output=True,text=True,check=True).stdout
    def test_unifying_receiver_is_offered_not_installed(self):
        out=self.plan({'lsusb':'Bus 001 Device 002: ID 046d:c52b Logitech Unifying Receiver\n'})
        self.assertIn('entry\topenlogi\t046d:c52b',out)
        self.assertNotIn('offer\topenlogi',out)
        self.assertNotIn('package\tsolaar\n',out)
        self.assertNotIn('package\topenlogi\n',out)
    def test_bluetooth_hidpp_device(self):
        out=self.plan({'hid-uevents':'HID_ID=0005:0000046D:0000B023\nHID_NAME=MX Master 3\n'})
        self.assertIn('entry\topenlogi\t046d:b023',out)
    def test_new_hidpp_device_identified_by_kernel_driver(self):
        out=self.plan({'hid-uevents':'DRIVER=logitech-hidpp\nHID_ID=0003:0000046D:0000FFFF\n'})
        self.assertIn('entry\topenlogi\t046d:ffff',out)
    def test_litra_glow_and_beam(self):
        for product in ('c900','c901'):
            self.assertIn('entry\topenlogi\t046d:'+product,self.plan({'lsusb':f'Bus 001 Device 002: ID 046d:{product} Logitech Litra\n'}))
    def test_logitech_uvc_class(self):
        self.assertIn('entry\topenlogi\t046d:082d',self.plan({'usb-video':'046d:082d\n'}))
    def test_unknown_camera_product_still_matches_uvc(self):
        self.assertIn('entry\topenlogi\t046d:ffff',self.plan({'usb-video':'046d:ffff\n'}))
    def test_no_logitech_control_and_unrelated_vendor(self):
        for changes in ({},{'lsusb':'Bus 001 Device 002: ID 046d:ffff unknown\n'},{'usb-video':'1234:082d\n'},{'hid-uevents':'HID_ID=0005:00001234:0000B023\n'}):
            self.assertNotIn('openlogi',self.plan(changes))
    def test_existing_copy_is_left_to_the_person(self):
        # no red by construction on a source that plans nothing for OpenLogi at all (the published 0.1.56 passes it): it keeps the
        # rule that an installed copy is not planned again; the plan's "found Logitech hardware" line is the positive part
        out=self.plan({'lsusb':'Bus 001 Device 002: ID 046d:c52b Receiver\n','openlogi-present':'yes\n'})
        self.assertIn('found\tLogitech hardware: 046d:c52b',out)
        self.assertNotIn('openlogi',out)
        self.assertNotIn('package\tsolaar\n',out)
    def test_solaar_the_person_installed_is_left_and_openlogi_is_only_offered(self):
        out=self.plan({'lsusb':'Bus 001 Device 002: ID 046d:c52b Receiver\n','solaar-present':'yes\n'})
        self.assertIn('offer\topenlogi\t046d:c52b',out)
        self.assertNotIn('entry\topenlogi',out)
        self.assertNotIn('package\tsolaar\n',out)
    def test_solaar_alone_without_a_logitech_device_plans_nothing_for_openlogi(self):
        # no red by construction: it only asserts an absence, which every source without OpenLogi in its plan also has
        self.assertNotIn('openlogi',self.plan({'solaar-present':'yes\n'}))
class Words(unittest.TestCase):
    """The sentences of the continuation (the review of the first hand-back), in the language files."""
    LANGS='en de es fr ja ko pl pt_BR zh_CN zh_TW'.split()
    def lang(self,name):
        import re
        return dict(re.findall(r'^LOCAL(\d+)="(.*)"$',(HERE/'lang'/name).read_text(encoding='utf-8'),re.M))
    def test_the_solaar_sentence_is_true_whoever_installed_solaar(self):
        """A Solaar there may be the person's or the one the edition's plan installs for a Lenovo receiver: the sentence says that
        Solaar is installed and stays, in no language that the person installed it."""
        said={'en':'yourself','de':'selbst','es':'usted instaló','fr':'vous-même','ja':'ご自分','ko':'직접','pl':'przez Ciebie','pt_BR':'você mesmo','zh_CN':'您自己','zh_TW':'您自己'}
        for name in self.LANGS:
            self.assertNotIn(said[name],self.lang(name)['164'],name)
        self.assertIn('Solaar is already installed and stays as it is',self.lang('en')['164'])
    def test_the_app_center_has_one_name_in_portuguese(self):
        words=self.lang('pt_BR')
        for number in ('164','165','251','252','253','254'):
            self.assertNotIn('centro de aplicativos',words[number],number)
        self.assertIn('central de aplicativos',words['165'])
    def test_the_held_problem_names_the_download_and_every_new_sentence_has_its_one_argument(self):
        for name in self.LANGS:
            words=self.lang(name)
            for number in ('250','255','256','257'):
                self.assertEqual(words[number].count('%s'),1,(name,number))
    def test_the_held_problem_keeps_the_translation_that_existed_and_is_not_english_in_nine_languages(self):
        """Round 1 had LOCAL250 in nine languages; replacing them by English plus %s lost them. The sentence is the earlier
        translation with the size sentence (%s) after it, as a sentence of its own."""
        english=self.lang('en')['250']
        starts={'de':'OpenLogi, das Programm','es':'OpenLogi, el programa','fr':'OpenLogi, le programme','ja':'Logitech デバイス用','ko':'Logitech 장치용',
                'pl':'OpenLogi, program dla','pt_BR':'O OpenLogi, o programa','zh_CN':'OpenLogi 是用于','zh_TW':'OpenLogi 是用於'}
        for name,start in starts.items():
            words=self.lang(name)['250']
            self.assertTrue(words.startswith(start),name)
            self.assertTrue(words.endswith(' %s'),name)
            self.assertNotIn('metered connection',words,name)
            self.assertNotEqual(words,english,name)
    def test_the_metered_unknown_sentence_is_the_app_centers_in_every_language(self):
        import json
        reader=HERE.parent/'sparky-stereo-apt/install-downloads/lang'
        for name in self.LANGS:
            same=json.loads((reader/(name+'.json')).read_text(encoding='utf-8'))['unknown'].replace('{why}','%s')
            self.assertEqual(self.lang(name)['256'],same,name)
if __name__=='__main__':unittest.main()
