"""Build YNM Raid Link's Windows app: one .exe, with Python inside (PyInstaller).

    pip install --require-hashes --only-binary=:all: -r tools/raidlink/build-requirements.txt
    python tools/raidlink/build.py

GitHub Actions runs this on a raidlink-X.Y.Z tag (.github/workflows/raidlink.yml). Output in
tools/raidlink/dist:
    YNM-Raid-Link-X.Y.Z.exe       the app (it installs itself when first opened)
    SHA256SUMS.txt                its fingerprint, to check a download against
    THIRD-PARTY-NOTICES.txt       the licences of what's inside it (also in the app: About > Licences)
The built app is opened once with --selftest before anything is kept: it must open its window, add a
made-up raid and write WoW's file, all in throwaway folders.
"""
import hashlib
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
BUILD = os.path.join(HERE, "build")
DIST = os.path.join(HERE, "dist")
NAME = "YNM Raid Link"


def version():
    with open(os.path.join(HERE, "raidlink.py"), encoding="utf-8") as f:
        m = re.search(r'^VERSION = "(\d+)\.(\d+)\.(\d+)"', f.read(), re.M)
    if not m:
        sys.exit("No VERSION in raidlink.py")
    return tuple(int(x) for x in m.groups())


def version_file(v, path):
    """The details Windows shows in the file's Properties > Details."""
    text = f"""VSVersionInfo(
  ffi=FixedFileInfo(filevers=({v[0]}, {v[1]}, {v[2]}, 0), prodvers=({v[0]}, {v[1]}, {v[2]}, 0),
                    mask=0x3f, flags=0x0, OS=0x40004, fileType=0x1, subtype=0x0, date=(0, 0)),
  kids=[
    StringFileInfo([StringTable('040904B0', [
      StringStruct('CompanyName', 'Yeah Nah Mate'),
      StringStruct('FileDescription', 'YNM Raid Link'),
      StringStruct('FileVersion', '{v[0]}.{v[1]}.{v[2]}'),
      StringStruct('InternalName', 'YNM Raid Link'),
      StringStruct('LegalCopyright', 'MIT licence. https://github.com/zacslip/yeahnahmate'),
      StringStruct('OriginalFilename', 'YNM Raid Link.exe'),
      StringStruct('ProductName', 'YNM Raid Link'),
      StringStruct('ProductVersion', '{v[0]}.{v[1]}.{v[2]}')])]),
    VarFileInfo([VarStruct('Translation', [1033, 1200])])
  ]
)
"""
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def pyinstaller_licence():
    from importlib import metadata
    dist = metadata.distribution("pyinstaller")
    for f in dist.files or ():
        if os.path.basename(str(f)).upper().startswith("COPYING"):
            return dist.locate_file(f).read_text(encoding="utf-8")
    sys.exit("PyInstaller's licence (COPYING.txt) not found")


def notices(path):
    """Our licence, then Python's (it lists everything Python's Windows build has inside: Tcl/Tk, OpenSSL,
    libffi, ...), then PyInstaller's."""
    parts = [("YNM Raid Link (part of Yeah Nah Mate)", os.path.join(ROOT, "LICENSE")),
             (f"Python {sys.version.split()[0]}", os.path.join(sys.base_prefix, "LICENSE.txt"))]
    out = ["YNM Raid Link is built with Python and PyInstaller. Their licences, and those of the parts\n"
           "Python includes, are below.\n"]
    for title, p in parts:
        with open(p, encoding="utf-8", errors="replace") as f:
            out.append(f"\n{'=' * 78}\n{title}\n{'=' * 78}\n\n{f.read()}")
    out.append(f"\n{'=' * 78}\nPyInstaller (its bootloader runs this app)\n{'=' * 78}\n\n{pyinstaller_licence()}")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("".join(out))


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def main():
    if sys.platform != "win32":
        sys.exit("Build on Windows.")
    v = version()
    vs = ".".join(map(str, v))
    shutil.rmtree(BUILD, ignore_errors=True)
    shutil.rmtree(DIST, ignore_errors=True)
    os.makedirs(BUILD)
    vfile, nfile = os.path.join(BUILD, "version_info.txt"), os.path.join(BUILD, "THIRD-PARTY-NOTICES.txt")
    version_file(v, vfile)
    notices(nfile)
    sep = os.pathsep
    cmd = [sys.executable, "-m", "PyInstaller", "--noconfirm", "--clean", "--onefile", "--windowed",
           "--name", NAME, "--icon", os.path.join(HERE, "assets", "crest.ico"), "--version-file", vfile,
           "--add-data", f"{os.path.join(HERE, 'assets')}{sep}assets", "--add-data", f"{nfile}{sep}.",
           "--exclude-module", "PIL", "--exclude-module", "lupa", "--exclude-module", "make_icons",
           "--exclude-module", "test_raidlink", "--exclude-module", "build",
           "--distpath", os.path.join(BUILD, "out"), "--workpath", os.path.join(BUILD, "work"),
           "--specpath", BUILD, os.path.join(HERE, "raidlink.py")]
    subprocess.run(cmd, check=True)
    exe = os.path.join(BUILD, "out", NAME + ".exe")

    # Open the built app once, as people will, but on throwaway folders.
    result = os.path.join(tempfile.mkdtemp(), "selftest.txt")
    run = subprocess.run([exe, "--selftest", result], timeout=180)
    said = open(result, encoding="utf-8").read().strip() if os.path.isfile(result) else "(nothing written)"
    if run.returncode != 0 or said != "ok":
        sys.exit(f"Self test failed (exit {run.returncode}):\n{said}")
    print("Self test: ok")

    os.makedirs(DIST)
    final = os.path.join(DIST, f"YNM-Raid-Link-{vs}.exe")
    shutil.copyfile(exe, final)
    shutil.copyfile(nfile, os.path.join(DIST, "THIRD-PARTY-NOTICES.txt"))
    with open(os.path.join(DIST, "SHA256SUMS.txt"), "w", encoding="utf-8", newline="\n") as f:
        f.write(f"{sha256(final)}  {os.path.basename(final)}\n")
    print(f"Built {final} ({os.path.getsize(final) // 1024} KB)")


if __name__ == "__main__":
    main()
