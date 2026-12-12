#!/usr/bin/env python3
"""Evren işçi koşucusu. Görev JSON'u okur, dosyaları Evren'e verir, dönen
search/replace parçalarını (tam ve tekil eşleşme şartıyla) uygular, doğrulama
komutunu çalıştırır; başarısızsa hatayı Evren'e geri verir (en fazla 3 tur),
olmazsa değişiklikleri geri alır. Yalnızca SONUC özetini basar.

Kullanım: python .orchestra/evren_task.py .orchestra/tasks/T1.json
Görev JSON: {id, goal, files:[düzenlenecek], context:[salt okunur], verify:"komut",
             rules:"ek kurallar", out_of_scope:"...", new_files_allowed:bool}
"""
import json, os, subprocess, sys, shutil, time, pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
EVREN = "C:/Users/Ozai/.gemini/config/skills/evrendp/scripts/evrendp.py"
LOGS = ROOT / ".orchestra" / "logs"
BAK = ROOT / ".orchestra" / "backup"
MAX_ROUNDS = 3

SYSTEM = """You are a senior engineer working on R-Ders (React+TypeScript+Vite app with a WebR engine and base-R analysis scripts; UI text in Turkish, identifiers in English).
You cannot run code. You receive complete file contents and a goal. Reply with ONLY valid JSON, no markdown fences:
{"edits":[{"path":"rel/path","old":"EXACT text copied from the file, unique in it","new":"replacement"}],
 "new_files":[{"path":"rel/path","content":"full content"}],  (new_files may also fully rewrite a small editable file, <150 lines)
 "notes":"max 3 short lines: what you changed, what you are unsure about"}
Rules: 'old' must match the file byte-for-byte (including indentation) and occur exactly once; keep it short but unique (3-8 lines). Make the smallest change that meets the goal. Never touch files not listed as editable. Do not rewrite whole files. Keep Turkish UI strings intact. If the goal cannot be met with the given files, return empty edits and explain in notes."""


def rd(p):
    with open(ROOT / p, "r", encoding="utf-8", newline="") as f:
        return f.read()


def wr(p, s):
    fp = ROOT / p
    fp.parent.mkdir(parents=True, exist_ok=True)
    with open(fp, "w", encoding="utf-8", newline="") as f:
        f.write(s)


def build_prompt(t, feedback):
    parts = [f"# GOAL\n{t['goal']}\n"]
    if t.get("rules"):
        parts.append(f"# PROJECT RULES\n{t['rules']}\n")
    if t.get("out_of_scope"):
        parts.append(f"# OUT OF SCOPE\n{t['out_of_scope']}\n")
    if t.get("verify"):
        parts.append(f"# ACCEPTANCE COMMAND (run by the harness afterwards)\n{t['verify']}\n")
    for p in t.get("context", []):
        parts.append(f"# READ-ONLY CONTEXT FILE: {p}\n{rd(p)}\n")
    for p in t["files"]:
        parts.append(f"# EDITABLE FILE: {p}\n{rd(p) if (ROOT / p).exists() else '(does not exist yet)'}\n")
    if feedback:
        parts.append(f"# PREVIOUS ATTEMPT FAILED - DIRECTIVE FROM LEAD\n{feedback}\nFix it. Send edits relative to the CURRENT file contents shown above.\n")
    return "\n".join(parts)


def call_evren(prompt, tag):
    LOGS.mkdir(parents=True, exist_ok=True)
    pf, sf, of = LOGS / f"{tag}.prompt.md", LOGS / "system.txt", LOGS / f"{tag}.out.json"
    pf.write_text(prompt, encoding="utf-8")
    sf.write_text(SYSTEM, encoding="utf-8")
    if of.exists():
        of.unlink()
    r = subprocess.run([sys.executable, "-I", EVREN, "--prompt-file", str(pf), "--system-file", str(sf),
                        "--json", "--effort", "low", "--max-tokens", "24000", "--timeout", "420",
                        "--out", str(of)], capture_output=True, text=True, encoding="utf-8", errors="replace")
    if not of.exists():
        return None, f"evren çıktı yok: {(r.stderr or r.stdout)[-400:]}"
    raw = of.read_text(encoding="utf-8").strip()
    if raw.startswith("```"):
        raw = raw.strip("`")
        raw = raw[raw.find("{"):]
    try:
        return json.loads(raw[raw.find("{"): raw.rfind("}") + 1]), None
    except Exception as e:
        return None, f"JSON ayrıştırılamadı: {e}; ilk 200: {raw[:200]}"


def apply(t, data):
    errs, touched = [], set()
    allowed = set(t["files"])
    for e in data.get("edits", []):
        p = e.get("path", "")
        if p not in allowed:
            errs.append(f"izinsiz dosya: {p}")
            continue
        s = rd(p)
        old, new = e["old"], e["new"]
        if "\r\n" in s:  # CRLF dosya: Evren LF görür
            old, new = old.replace("\r\n", "\n").replace("\n", "\r\n"), new.replace("\r\n", "\n").replace("\n", "\r\n")
        n = s.count(old)
        if n != 1:
            errs.append(f"{p}: 'old' {n} kez eşleşti (1 olmalı): {e['old'][:70]!r}")
            continue
        wr(p, s.replace(old, new, 1))
        touched.add(p)
    for nf in data.get("new_files", []):
        if not t.get("new_files_allowed") and nf.get("path") not in allowed:
            errs.append(f"yeni dosya izni yok: {nf.get('path')}")
            continue
        wr(nf["path"], nf["content"])
        touched.add(nf["path"])
    return errs, touched


def run_verify(cmd):
    if not cmd:
        return True, ""
    r = subprocess.run(["bash", "-c", cmd], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=900)
    out = (r.stdout + "\n" + r.stderr)[-2500:]
    return r.returncode == 0, out


def main():
    try:
        sys.stdout.reconfigure(encoding="utf-8")
    except Exception:
        pass
    t = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
    tid = t["id"]
    snap = BAK / tid
    shutil.rmtree(snap, ignore_errors=True)
    for p in t["files"]:
        if (ROOT / p).exists():
            (snap / p).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / p, snap / p)
    feedback, all_touched, notes = "", set(), ""
    for rnd in range(1, MAX_ROUNDS + 1):
        data, err = call_evren(build_prompt(t, feedback), f"{tid}-r{rnd}")
        if err:
            feedback = f"Önceki yanıt kullanılamadı: {err}. Yalnızca geçerli JSON gönder."
            continue
        notes = str(data.get("notes", ""))[:300]
        pre = {p: (rd(p) if (ROOT / p).exists() else None) for p in set(t["files"]) | {n.get("path") for n in data.get("new_files", [])}}
        errs, touched = apply(t, data)
        if errs:  # atomik: hiçbir şey yazılmasın
            for p, c in pre.items():
                if c is None:
                    if (ROOT / p).exists(): (ROOT / p).unlink()
                else:
                    wr(p, c)
            touched = set()
        all_touched |= touched
        if errs:
            feedback = "Şu düzenlemeler uygulanamadı; HİÇBİR değişiklik yazılmadı, dosyalar özgün halinde:\n" + "\n".join(errs) + "\nİpucu: tek satırlık, çok kısa ve benzersiz 'old' parçaları seç; küçük (<150 satır) dosyaları new_files ile TAM içerik olarak yeniden yazabilirsin."
            continue
        if not touched:
            if feedback.startswith("Doğrulama"):
                feedback += "\nYour previous reply made no edits, but the acceptance command still fails. The file is NOT yet fixed. Propose real edits."
                continue
            print(f"SONUC: {tid} DEĞİŞİKLİK YOK (tur {rnd}). Evren notu: {notes}")
            return 2
        ok, out = run_verify(t.get("verify"))
        if ok:
            print(f"SONUC: {tid} GEÇTİ (tur {rnd}). Dosyalar: {sorted(all_touched)}. Evren notu: {notes}")
            return 0
        feedback = f"Doğrulama komutu BAŞARISIZ. Çıktının sonu:\n{out}"
    for p in t["files"]:  # geri al
        if (snap / p).exists():
            shutil.copy2(snap / p, ROOT / p)
        elif (ROOT / p).exists() and p in all_touched:
            (ROOT / p).unlink()
    print(f"SONUC: {tid} BAŞARISIZ, geri alındı ({MAX_ROUNDS} tur). Son geri bildirim: {feedback[:600]}")
    return 1


if __name__ == "__main__":
    sys.exit(main())
