"""Shared, dependency-free installation manager. Run from an extracted release."""
import argparse, hashlib, json, os, re, shutil, subprocess, sys, tempfile, uuid
from pathlib import Path
from zipfile import ZipFile
from xml.etree import ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / 'src'
def require(ok, message):
    if not ok:
        raise ValueError(message)

def load(path):
    def unique(pairs):
        result = {}
        for k, v in pairs:
            require(k not in result, f'Duplicate setting {k}')
            result[k] = v
        return result
    return json.loads(path.read_text(encoding='utf-8-sig'), object_pairs_hook=unique)

META = load(ROOT/'project.json')
ID = META['id']
SCHEMA = META['settings']
HOME = Path.home()/'.game-mod-settings'/ID
DEFAULT = ROOT/'config'/'settings.json'
PROFILE = HOME/'settings.json'
RECEIPT = '.mod-install.json'

def digest(data):
    return hashlib.sha256(data).hexdigest()

def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data if isinstance(data,bytes) else data.encode('utf8'))

def checked(data):
    require(type(data) is dict, 'Configuration must be a JSON object.')
    require(not (set(data)-set(SCHEMA)), 'Unknown settings: '+str(set(data)-set(SCHEMA)))
    values = {}
    for key,(default,limits,description) in SCHEMA.items():
        x = data.get(key, default)
        if type(default) == bool:
            valid = type(x) == bool
        elif type(default) == str:
            valid = type(x) == str and x in limits
        else:
            valid = type(x) in ([int] if type(default)==int else [int,float]) and limits[0] <= x <= limits[1]
        require(valid, f'Invalid value for {key}. See README.md for permitted values.')
        values[key] = x
    return values

def config(arg):
    src = Path(arg).resolve() if arg else PROFILE if PROFILE.exists() else DEFAULT
    print('Using', src)
    values=checked(load(src))
    return values

def save_config(values):
    require(not PROFILE.is_symlink(),'Settings path is a link.')
    PROFILE.parent.mkdir(parents=True,exist_ok=True)
    if PROFILE.exists() and load(PROFILE)==values:
        return
    tmp = PROFILE.with_name(uuid.uuid4().hex+'.tmp')
    write(tmp,json.dumps(values,indent=2)+'\n')
    tmp.replace(PROFILE)
    print('Settings saved at',PROFILE)

def windows_documents():
    import winreg
    with winreg.OpenKey(winreg.HKEY_CURRENT_USER,r'Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders') as key:
        return Path(os.path.expandvars(winreg.QueryValueEx(key,'Personal')[0]))

def steam():
    paths = [Path.home()/'.steam/steam',Path.home()/'.local/share/Steam',
             Path.home()/'Library/Application Support/Steam',
             Path.home()/'.var/app/com.valvesoftware.Steam/.local/share/Steam']
    if os.name=='nt':
        import winreg
        paths.append(Path(os.environ.get('ProgramFiles(x86)',''))/'Steam')
        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER,r'Software\Valve\Steam') as key:
                paths.append(Path(winreg.QueryValueEx(key,'SteamPath')[0]))
        except OSError:
            pass
        for letter in 'CDEFGHIJKLMNOPQRSTUVWXYZ':
            paths.extend([Path(letter+':/SteamLibrary'),Path(letter+':/Steam')])
    for p in paths.copy():
        vdf = p/'steamapps/libraryfolders.vdf'
        if vdf.is_file():
            paths.extend(Path(s.replace('\\\\','\\')) for s in re.findall(r'"path"\s+"([^"]+)"',vdf.read_text(errors='replace')))
    return sorted({(p/'steamapps').resolve() for p in paths if (p/'steamapps').is_dir()})

def discover():
    if META.get('profile'):
        if os.name=='nt':
            p=META['profile']
            base=windows_documents() if p[0]=='Documents' else Path(os.environ[p[0]])
            yield base/p[1]
        elif sys.platform.startswith('linux'):
            if ID=='apex':
                yield Path.home()/'.local/share/7DaysToDie'
            if ID=='sogdia':
                yield Path.home()/'.config/unity3d/MohawkGames/OldWorld'
            for lib in steam():
                user=lib/'compatdata'/META['app']/'pfx/drive_c/users/steamuser'
                base={'APPDATA':'AppData/Roaming','LOCALAPPDATA':'AppData/Local','Documents':'Documents'}[META['profile'][0]]
                yield user/base/META['profile'][1]
        else:
            yield Path.home()/'Library/Application Support'/META['mac']
        return
    for lib in steam():
        for name in META['folders']:
            yield lib/'common'/name
        acf=lib/('appmanifest_'+META['app']+'.acf')
        if acf.is_file():
            match=re.search(r'"installdir"\s+"([^"/\\]+)"',acf.read_text(errors='ignore'))
            if match:
                yield lib/'common'/match[1]
    if os.name=='nt':
        for letter in 'CDEFGHIJKLMNOPQRSTUVWXYZ':
            for folder in (Path(letter+':/Games'),Path(letter+':/GOG Games'),Path(letter+':/')):
                if folder.is_dir():
                    for name in META['folders']:
                        yield from folder.glob(name+'*')

def suitable(path):
    if META.get('profile'):
        return path.is_dir() and ((path/'Mods').is_dir() or path.name.lower() in META['profileNames'])
    return all((path/name).is_file() for name in META['markers'])

def select(path):
    if path:
        target=Path(path.strip('"')).expanduser().resolve()
    else:
        choices=sorted({p.resolve() for p in discover() if suitable(p)})
        if len(choices)==1:
            target=choices[0]
        else:
            for i,item in enumerate(choices,1):
                print(i,item)
            text=input('Enter the active folder path or its number. Enter cancels: ').strip()
            require(text,'Cancelled.')
            if text.isdecimal():
                require(1<=int(text)<=len(choices),'Unknown number.')
                target=choices[int(text)-1]
            else:
                target=Path(text.strip('"')).expanduser().resolve()
    require(suitable(target),'Wrong folder. Launch the game once and check the target described in README.md.')
    print('Selected',target)
    return target

def run():
    ap=argparse.ArgumentParser(description=META['repo'])
    ap.add_argument('action',choices=['install','uninstall','check'])
    ap.add_argument('folder',nargs='?')
    ap.add_argument('--config')
    ap.add_argument('--purge-config',action='store_true')
    a=ap.parse_args()
    require(sys.version_info>=(3,10),'Install Python 3.10 or newer.')
    require(os.name=='nt' or META['platform']!='windows' and (sys.platform!='darwin' or META['platform']=='profiles'),
            'This framework requires Windows. See README.md.')
    remove=a.action=='uninstall'
    if os.name=='nt':
        tasks=subprocess.run([str(Path(os.environ['SystemRoot'])/'System32/WindowsPowerShell/v1.0/powershell.exe'),'-NoProfile','-NonInteractive','-Command','(Get-Process).ProcessName'],capture_output=True,check=True).stdout.lower()
        require(not any(proc.lower().removesuffix('.exe').encode() in tasks.splitlines() for proc in META['process']), 'Close the game first.')
    values={} if remove else config(a.config)
    base=select(a.folder)
    deploy(base,values,remove,a.action=='check')
    if remove and a.purge_config:
        PROFILE.unlink(missing_ok=True)
        print('Removed personal settings. Backups retained.')
    if a.action=='install':
        save_config(values)


def deploy(base,setting,remove,check=False):
    args=['powershell.exe','-NoProfile','-ExecutionPolicy','Bypass','-File',str(SRC/'Manager.ps1'),'-GameRoot',str(base)]
    if remove:
        args.append('-Remove')
    if check:
        args.append('-CheckOnly')
    if setting.get('terrace'):
        args.append('-Terrace')
    subprocess.run(args,check=True)

if __name__=='__main__':
    try:
        run()
    except (Exception, KeyboardInterrupt) as ex:
        print('Setup failed:',str(ex) or type(ex).__name__,file=sys.stderr)
        sys.exit(1)

