"""One-time, recoverable taxonomy migration. Dry-run unless --apply is given."""
import argparse
import hashlib
import json
import os
import posixpath
import re
import shutil
import subprocess
from datetime import datetime
from pathlib import Path
from urllib.parse import unquote, quote

SITE = Path(__file__).resolve().parent.parent
VAULT = Path('D:/wp/ctf')
ROOTS = ['CTF', '渗透', '取证', '工具', '大数据', 'AWDP']
TOOLS = {
    'Web': 'burpsuite curl dirsearch feroxbuster ffuf gobuster httpie nikto sqlmap wfuzz commix dalfox Gopherus nuclei sqlmap-dev Struts2-Scan Struts2扫描 SSH-Terrapin-Attack',
    '内网与网络': 'bloodhound impacket-scripts ldapsearch netexec responder smbclient nmap Nmap_详细使用手册 openvpn socat ss wireguard-tools ngrok OpenVPN-Connect awdp-user-vpnfile1-30',
    'Pwn': 'checksec gdb-multiarch gdb glibc-all-in-one libc-database libc-database使用说明 objdump one-gadget one_gadget patchelf pwntools python3-pwntools readelf rlwrap ropgadget ROPgadget ROPgadget 1 seccomp-tools libc-offset-utools-plugin pwn-asm-utools-plugin AwdPwnPatcher AwdPwnPatcherREADME',
    'Reverse': 'adb apktool file ghidra jadx radare2 strings xxd Exeinfo_PE_中文使用说明 PEiD_中文使用文档 PEiD_DIE_交叉检测壳 pyinstxtractor PyLingual Detect-It-Easy DIE IDA-Pro PEiD upx malcat',
    '取证': 'binwalk exiftool libimage-exiftool-perl foremost journalctl pdfid testdisk the-sleuth-kit sleuthkit tcpdump tshark wireshark yara Arsenal-Image-Mounter AIM_diff browser_dbs Dokany MemProcFS Realm-Studio Sandboxie-Plus 焚靖 血瞳插件 D_Safe',
    '密码学与口令': 'hash-identifier hashcat hashid hydra john john-the-ripper openssl',
    '系统与环境': 'python3 systemctl 环境变量挂载 总结 7zr Hello_CTF-Shell',
    '字典与资源': 'seclists wordlists',
}

def tool_domain(stem):
    for domain, names in TOOLS.items():
        if stem.casefold() in [s.casefold() for s in names.split()]:
            return domain
    if stem == 'ROPgadget 1':
        return 'Pwn'
    return None

def classify(rel):
    p = Path(rel); s = p.stem; parts = p.parts
    if parts[0] in ROOTS or 'assets' in parts:
        return None
    if parts[0] == '04-tools-systems' or parts[:2] == ('00-handbook', 'tool'):
        if s == 'README':
            return None  # old navigation pages; Hugo generates the new folder navigation
        domain = tool_domain(s)
        if not domain:
            return None
        variant = '手册' if parts[0] == '00-handbook' else ('Windows' if parts[1] == 'windows' else ('分类手册' if '按使用领域整理' in parts else 'Kali'))
        return f'工具/{domain}/{variant}/{p.name}'
    if parts[0] == '00-handbook':
        domain = {'01-Web': ('渗透','Web'), '02-Pwn': ('CTF','Pwn'), '03-Reverse': ('CTF','Reverse'), '04-Forensics': ('取证','综合'), '05-AD-内网': ('渗透','内网'), '06-AWDP-流量与加固': ('AWDP','综合'), '07-Crypto-口令': ('CTF','Crypto'), '08-Mobile': ('渗透','移动安全')}
        if len(parts) == 2:
            return f'CTF/综合/基础/{p.name}'
        if parts[1] == '09-AWD':
            return f'AWDP/{"Web" if "Web" in s else "Pwn"}/AWD加固/{p.name}'
        root, sub = domain[parts[1]]
        return f'{root}/{sub}/基础/{p.name}'
    if parts[0] == '02-awdp':
        sub = 'Pwn' if s == 'awdp-pwn' else ('Web' if 'web' in s.lower() else ('Reverse' if 'proto' in s else '综合'))
        return f'AWDP/{sub}/基础/{p.name}'
    if parts[0] == '03-knowledge':
        return {'流量分析': f'取证/流量分析/题库/{p.name}', '网络攻防技术': f'渗透/综合/基础/{p.name}', 'CVE': f'渗透/Web/漏洞研究/{p.name}', 'pandas使用方法': f'大数据/数据分析/基础/{p.name}'}.get(s)
    if parts[0] == 'class':
        return f'CTF/Pwn/题库/MOECTF2025/{"/".join(parts[2:])}'
    if parts[0] == 'ctfshow':
        if len(parts) == 2:
            domain = {'crypto':'Crypto', 'stega':'Misc'}.get(s, '综合')
            kind = '基础' if '流程' in s else '题库'
        else:
            domain = 'Pwn' if parts[1] == 'pwn' else 'Web'
            kind = '题库' if s in ('pwn','WEB','XSS学习靶场1') else '基础'
        return f'CTF/{domain}/{kind}/CTFshow/{p.name}'
    if parts[0] == '01-competition':
        if parts[1] == 'big-data':
            return f'大数据/智能警务/比赛/{p.name}'
        if parts[1] == 'competitions':
            if parts[2] == 'ctf':
                if s.startswith('solar'):
                    return f'取证/应急响应/比赛/{p.name}'
                domain = {'星芒':'Pwn','polaris':'Pwn','香港ai':'Crypto','lilacCTF2026':'Web','Unictf2026':'Web'}.get(s, '综合')
                return f'CTF/{domain}/比赛/{p.name}'
            special = {'服务器取证总结': ('取证','服务器','基础'), 'PGS2025初赛服务器取证数据位置': ('取证','服务器','比赛'), '邮件取证': ('取证','邮件','基础'), 'exe取证总结': ('取证','恶意样本','基础'), 'forensics': ('取证','综合','基础'), 'Docker使用速查': ('工具','系统与环境','手册'), 'GRUB说明': ('工具','系统与环境','手册'), 'K8s集群搭建与运维指南': ('工具','系统与环境','手册'), 'ssh': ('工具','内网与网络','手册')}
            root, domain, kind = special.get(s, ('取证','综合','比赛'))
            return f'{root}/{domain}/{kind}/{p.name}'
        if s == 'pwntools 常用命令速查表':
            return f'工具/Pwn/手册/{p.name}'
        if s == 'CVE':
            return f'渗透/Web/漏洞研究/NSSCTF/{p.name}'
        if 'java反序列化' in parts:
            kind = '题库' if s.endswith('配套题WP') else '基础'
            return f'CTF/Web/{kind}/Java反序列化/{p.name}'
        domain = 'Pwn' if s == 'pwn' else ('Misc' if s == 'misc' else ('综合' if s in ('ctf-plus','nssctf','newstar') else 'Web'))
        return f'CTF/{domain}/题库/{parts[-2]}/{p.name}'
    return None

def main():
    parser = argparse.ArgumentParser(); parser.add_argument('--apply', action='store_true'); args = parser.parse_args()
    notes = sorted(VAULT.rglob('*.md'))
    mapping = {p.relative_to(VAULT).as_posix(): classify(p.relative_to(VAULT).as_posix()) for p in notes}
    mapping = {k:v for k,v in mapping.items() if v}
    if not mapping:
        raise SystemExit('No unmigrated notes found; nothing changed.')
    assert len(set(v.casefold() for v in mapping.values())) == len(mapping), 'Destination collision'
    for dest in mapping.values():
        assert not (VAULT / dest).exists(), f'Existing target: {dest}'
    print(json.dumps({'move':len(mapping), 'leave':len(notes)-len(mapping), 'categories':{r:sum(v.startswith(r+'/') for v in mapping.values()) for r in ROOTS}}, ensure_ascii=False))
    if not args.apply:
        return
    backup = SITE.parent / '.audit' / ('taxonomy-' + datetime.now().strftime('%Y%m%d-%H%M%S'))
    backup.mkdir(parents=True)
    # Backup every Markdown file, including untouched files, before the first move.
    for p in notes:
        target = backup / 'vault' / p.relative_to(VAULT)
        target.parent.mkdir(parents=True, exist_ok=True); shutil.copy2(p, target)
    (backup/'migration.json').write_text(json.dumps(mapping, ensure_ascii=False, indent=2), encoding='utf-8')
    hugo = SITE.parent/'tools/hugo/hugo.exe'
    import csv, io
    rows = csv.DictReader(io.StringIO(subprocess.check_output([str(hugo),'list','all','--source',str(SITE)], encoding='utf-8')))
    old_urls = {r['path'].replace('content/knowledge/',''):r['permalink'] for r in rows}
    aliases = {}
    hashes = {}
    for old,new in mapping.items():
        source = VAULT/old; target = VAULT/new
        hashes[old] = hashlib.sha256(source.read_bytes()).hexdigest()
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.move(str(source),str(target))
        if old in old_urls:
            from urllib.parse import urlsplit
            url = urlsplit(old_urls[old]).path
            if url.startswith('/wp/'):
                url = url[3:]
            aliases[new] = [url]
    # Repair explicit relative note/image links. Wiki basenames keep working in Obsidian.
    for old,new in mapping.items():
        target = VAULT/new; stat = target.stat(); text = target.read_text(encoding='utf-8-sig')
        def rewrite(match):
            value = match[2]; decoded = unquote(value.strip('<>'))
            if re.match(r'^[a-zA-Z][\w+.-]*:',decoded) or decoded.startswith(('#','/')):
                return match[0]
            path, sep, fragment = decoded.partition('#')
            resolved = posixpath.normpath(posixpath.join(posixpath.dirname(old),path))
            if resolved in mapping:
                resolved = mapping[resolved]
            elif not (VAULT/resolved).exists():
                return match[0]
            relative = posixpath.relpath(resolved,posixpath.dirname(new))
            return match[1] + '<' + relative + (sep+fragment if sep else '') + '>' + match[3]
        text2 = re.sub(r'(!?\[[^\]\n]*\]\()(<[^>\n]+>|[^)\s]+)(\))', rewrite, text)
        if text2 != text:
            target.write_text(text2, encoding='utf-8', newline='')
            os.utime(target, ns=(stat.st_atime_ns, stat.st_mtime_ns))
        assert (backup/'vault'/old).is_file()
    (SITE/'data/notealiases.json').write_text(json.dumps(aliases, ensure_ascii=False, indent=2),encoding='utf-8')
    (backup/'hashes.json').write_text(json.dumps(hashes,indent=2),encoding='utf-8')
    print(f'Backup and reversible migration manifest: {backup}')
    print(f'Preserved old URLs: {len(aliases)}')

if __name__ == '__main__':
    main()
