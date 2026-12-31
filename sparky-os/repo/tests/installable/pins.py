"""Exercise the installability checker's static pin selectors, record order and designed limits."""
import importlib.util
import unittest
from pathlib import Path

checker = Path(__file__).resolve().parents[2] / "check-installable.py"
spec = importlib.util.spec_from_file_location("check_installable", checker)
ci = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ci)


class StaticPins(unittest.TestCase):
    def setUp(self):
        self.package = {"Package": "libexample", "Source": "example (1)", "Architecture": "i386",
                        "Version": "1", "_origin": "Debian", "_host": "deb.debian.org"}

    def pins(self, package, priority=-1, pin="release o=Debian"):
        return f"Package: {package}\nPin: {pin}\nPin-Priority: {priority}\n"

    def blocked(self, rules, **entry):
        return ci.Pins({"test": (rules, "fixture")}, "amd64").blocked(self.package | entry)

    def test_literal_architectures_and_source(self):
        for selector in ("libexample:i386", "libexample:any", "src:example:i386", "src:example:any"):
            with self.subTest(selector=selector):
                self.assertTrue(self.blocked(self.pins(selector)))
        for selector in ("libexample", "libexample:native", "libexample:amd64", "src:example", "example:any"):
            with self.subTest(selector=selector):
                self.assertFalse(self.blocked(self.pins(selector)))
        self.assertTrue(self.blocked(self.pins("libexample:native"), Architecture="all"))
        self.assertFalse(self.blocked(self.pins("src:native"), Package="src", Architecture="amd64"))
        self.assertTrue(self.blocked(self.pins("src:native"), Source="native", Architecture="amd64"))

    def test_patterns_share_literal_records(self):
        self.assertTrue(self.blocked(self.pins("other:i386 libex*:/nonmatching/ /^libexample$/:i386")))
        self.assertTrue(self.blocked(self.pins("other:i386 src:exam?le:any")))
        self.assertFalse(self.blocked(self.pins("other:i386 src:exam?le:native")))

    def test_first_matching_specific_record_wins(self):
        rules = "\n".join((self.pins("*"), self.pins("libexample:i386", 995, "version 2"),
                           self.pins("libexample:any", 990), self.pins("src:example:i386")))
        self.assertFalse(self.blocked(rules))
        self.assertTrue(self.blocked(rules, Package="unrelated", Source="unrelated"))
        self.assertFalse(self.blocked(self.pins("libexample:i386"), _origin="Other"))


class MesaOpenclPair(unittest.TestCase):
    """The designed limit for the OpenCL ICD twins holds for any LLVM version, the same on both sides."""
    versions = {"amd64": "26.2.8-2+stereo3d1+lc1", "i386": "26.2.8-2+stereo3d1+lc1"}

    def reason(self, log, package="mesa-opencl-icd", versions=None):
        return ci.mesa_opencl_pair_reason("mesa", package, versions or self.versions, log)

    def test_llvm_versions(self):
        for n in ("21", "22"):
            self.assertTrue(self.reason(f"libclang-cpp{n}:amd64 Conflicts libclang-cpp{n}:i386"))
        self.assertTrue(self.reason("libclang-cpp22:amd64 Conflicts libclang-cpp22:i386", "mesa-opencl-icd-dbgsym"))

    def test_not_designed(self):
        self.assertFalse(self.reason("libclang-cpp21:amd64 Conflicts libclang-cpp22:i386"))
        self.assertFalse(self.reason("libclc-22 but it is not going to be installed"))
        self.assertFalse(self.reason("libclang-cpp22:amd64 Conflicts libclang-cpp22:i386",
                                     versions={"amd64": "26.2.8-2+stereo3d1+lc1", "i386": "26.1.6-1+stereo3d29+lc1"}))


class GStreamerQt6ForI386(unittest.TestCase):
    solver_log = ("Unsatisfied dependencies:\n"
                  " gstreamer1.0-qt6:i386 : Depends: libqt6core6t64:i386 (>= 6.11.2) but it is not installable\n")

    def reason(self, **changed):
        words = {"source": "gst-plugins-good1.0-dmo", "package": "gstreamer1.0-qt6", "architecture": "i386",
                 "solver_log": self.solver_log} | changed
        return ci.qt6_i386_reason(**words)

    def test_missing_i386_qt6(self):
        self.assertIn("no i386 Qt 6", self.reason())
        self.assertTrue(self.reason(package="gstreamer1.0-qt6-dbgsym"))

    def test_not_designed(self):
        self.assertFalse(self.reason(architecture="amd64"))
        self.assertFalse(self.reason(package="gstreamer1.0-qt5"))
        self.assertFalse(self.reason(source="gst-plugins-good1.0"))
        self.assertFalse(self.reason(solver_log=" gstreamer1.0-qt6:i386 : Depends: libgudev-1.0-0:i386 but it is not installable"))
        self.assertFalse(self.reason(solver_log=self.solver_log.replace("not installable", "not going to be installed")))


if __name__ == "__main__":
    unittest.main()
