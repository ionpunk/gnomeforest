"""Review page for the cast: concept art candidates and animated walk sheets per character.
Usage: python tools/biped_sheets/build_cast_page.py   -> .development/cast/report/cast.html (single self-contained file)"""
import base64, json, re
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
CAST = json.loads((Path(__file__).parent / "cast.json").read_text())["cast"]
DEV = ROOT / ".development"
b64 = lambda p: "data:image/png;base64," + base64.b64encode(p.read_bytes()).decode()
picks = json.loads((DEV / "cast" / "concept_picks.json").read_text()) if (DEV / "cast" / "concept_picks.json").exists() else {}
people = []
for name, c in CAST.items():
    concepts = [{"label": p.stem + ("  (picked)" if picks.get(name) and p.stem.endswith(f"_s{picks[name]}") else ""), "src": b64(p)} for p in sorted((DEV / "cast" / "concept").glob(f"{name}_s*.png"))]
    sheets = [{"label": p.stem.replace("_game", ""), "src": b64(p)} for p in sorted((DEV / "biped-sheets").glob(f"{name}_s*_game.png"))]
    people.append({"name": name, "role": c["role"], "look": c["sprite"], "concepts": concepts, "sheets": sheets})
html = """<!doctype html><meta charset=utf-8><title>Wild Deep cast</title>
<style>body{background:#2b2a26;color:#ddd;font:14px sans-serif;margin:16px}h2{color:#f0d9a0;margin:28px 0 2px;text-transform:capitalize}
.role{color:#999;font-size:12px}.look{color:#aaa;font-size:12px;max-width:900px;margin-bottom:6px}.row{display:flex;flex-wrap:wrap;gap:14px;align-items:flex-start}
.c img{height:420px;background:#8a8a86}.c{font-size:11px;color:#888}.s{background:#3a3832;padding:6px;border-radius:6px;font-size:11px;color:#999}
.s .r{display:flex;gap:3px}canvas{image-rendering:pixelated;width:128px;height:128px;background:#4d6b3a}.lbl{display:flex;gap:3px}.lbl span{width:128px;text-align:center}</style>
<div>Concept art = full-size source of truth (768x1024, shown scaled down for pixel look only here). Walk sheets: 7 fps, frames 0,1,2,1 at 4x nearest. Columns: down, left, right, up.</div><div id=root></div>
<script>const P=__DATA__,seq=[0,1,2,1],cards=[],root=document.getElementById('root');
for(const p of P){const h=document.createElement('div');h.innerHTML='<h2>'+p.name.replace(/_/g,' ')+'</h2><div class=role>'+p.role+'</div><div class=look>'+p.look+'</div>';root.appendChild(h);
 const r1=document.createElement('div');r1.className='row';for(const c of p.concepts){const d=document.createElement('div');d.className='c';d.innerHTML='<img src="'+c.src+'"><div>'+c.label+'</div>';r1.appendChild(d);}root.appendChild(r1);
 const r2=document.createElement('div');r2.className='row';r2.style.marginTop='10px';for(const s of p.sheets){const img=new Image();img.src=s.src;const d=document.createElement('div');d.className='s';d.innerHTML='<div>'+s.label+'</div><div class=r></div><div class=lbl><span>down</span><span>left</span><span>right</span><span>up</span></div>';const row=d.querySelector('.r'),cs=[];
  for(let k=0;k<4;k++){const cv=document.createElement('canvas');cv.width=cv.height=32;row.appendChild(cv);cs.push(cv.getContext('2d'));}r2.appendChild(d);cards.push({img,cs});}root.appendChild(r2);}
let t=0;setInterval(()=>{t++;const f=seq[t%4];for(const{img,cs}of cards){if(!img.complete)continue;cs.forEach((g,r)=>{g.clearRect(0,0,32,32);g.drawImage(img,f*32,r*32,32,32,0,0,32,32);});}},1000/7);</script>"""
out = DEV / "cast" / "report"; out.mkdir(parents=True, exist_ok=True)
(out / "cast.html").write_text(html.replace("__DATA__", json.dumps(people)), encoding="utf-8")
print("wrote", out / "cast.html", sum(len(p["concepts"]) for p in people), "concepts", sum(len(p["sheets"]) for p in people), "sheets")
