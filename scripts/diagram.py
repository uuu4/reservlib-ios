"""Sunum ve blog için iş akışı şeması: mimari + rezervasyon yaşam döngüsü.
Türkçe ve İngilizce iki HTML üretir; PNG'ye Chrome headless ile çevrilir:
    python3 -I scripts/diagram.py docs/
"""
import pathlib
import sys

T = {
    "tr": dict(
        lang="tr",
        title="ReservLib iOS · iş akışı",
        sub="Django web uygulamasının kuralları Swift paketine taşındı; arayüz SwiftUI, veri telefonda.",
        arch="Mimari", life="Rezervasyon yaşam döngüsü",
        web="Django web uygulaması", web_l=["rules.py · iş kuralları", "services.py · işlemler", "Django testleri"],
        port="kurallar birebir taşındı",
        core="ReservLibCore", core_k="Swift Package", core_l=["Rules · saf kural fonksiyonları", "Library · rezervasyon, check-in, oda, hesap",
                                                              "Queries · ekran hesapları", "Password · PBKDF2-SHA256"],
        store="AppStore", store_k="@Observable", store_l=["oturum (30 dk boşta kapanır)", "uygulama saati + demo saati", "bildirim şeridi"],
        ui="SwiftUI ekranları", ui_l=["Öğrenci: Odalar · Oda · Rezervasyonlarım · Profil", "Görevli: Doluluk · Oda yönetimi · Profil"],
        disk="library.json", disk_k="Application Support · dosya koruması",
        tests="Testler", tests_l=["XCTest · 46 çekirdek testi", "XCUITest · 5 uçtan uca akış"],
        s1="Oda seç", s1k="bugün kalan boş dilim",
        s2="Gün ve saat", s2k="8 gün · 08.00–22.00",
        s3="Rezerve et", s3k="günde ≤ 3 saat · çakışma yok",
        pend="Bekliyor",
        b1="ilk 15 dk içinde oda kodu", st1="Check-in yapıldı",
        b2="15 dk geçti", st2="Gelinmedi", b2b="30 günde 3. kez", st2b="7 gün kısıt",
        b3="başlamadan iptal · oda pasife alındı", st3="İptal", st3k="ceza yok",
        foot="Görevli ekranı açıldıkça gelmeyenler işaretlenir, oda boşalır ve doluluk tablosu güncellenir.",
    ),
    "en": dict(
        lang="en",
        title="ReservLib iOS · workflow",
        sub="the Django web app's rules moved into a Swift package; SwiftUI on top, data stays on the phone.",
        arch="Architecture", life="Reservation lifecycle",
        web="Django web app", web_l=["rules.py · business rules", "services.py · operations", "Django tests"],
        port="rules ported one to one",
        core="ReservLibCore", core_k="Swift Package", core_l=["Rules · pure rule functions", "Library · booking, check-in, rooms, accounts",
                                                              "Queries · screen calculations", "Password · PBKDF2-SHA256"],
        store="AppStore", store_k="@Observable", store_l=["session (closes after 30 min idle)", "app clock + demo clock", "flash banner"],
        ui="SwiftUI screens", ui_l=["Student: Rooms · Room · My bookings · Profile", "Staff: Occupancy · Room admin · Profile"],
        disk="library.json", disk_k="Application Support · file protection",
        tests="Tests", tests_l=["XCTest · 46 core tests", "XCUITest · 5 end-to-end flows"],
        s1="Pick a room", s1k="free slots left today",
        s2="Day and hour", s2k="8 days · 08:00–22:00",
        s3="Book", s3k="≤ 3 h per day · no overlap",
        pend="Pending",
        b1="room code within 15 min", st1="Checked in",
        b2="15 min passed", st2="No-show", b2b="3rd in 30 days", st2b="7-day ban",
        b3="cancelled before start · room deactivated", st3="Cancelled", st3k="no penalty",
        foot="Every time the staff screen opens, no-shows are marked, rooms are freed and the occupancy grid refreshes.",
    ),
}

CSS = """
*{box-sizing:border-box;margin:0}
body{width:1800px;background:#f8f3e9;font-family:-apple-system,"SF Pro Text","Helvetica Neue",sans-serif;color:#1c2541;padding:56px 64px 48px}
h1{font:700 46px/1.1 "New York","Iowan Old Style",Georgia,serif;letter-spacing:-.5px}
.sub{font-size:20px;color:#5d6478;margin-top:10px}
.spines{display:flex;gap:5px;align-items:flex-end;float:right;margin-top:-6px;border-bottom:4px solid #1c2541;padding:0 6px}
.spines i{display:block;width:17px;border-radius:4px 4px 0 0}
h2{font:600 15px/1 -apple-system,sans-serif;letter-spacing:2.4px;text-transform:uppercase;color:#0f766e;margin:46px 0 18px}
.row{display:flex;align-items:stretch;gap:0}
.box{background:#fff;border:1.5px solid #e4dccb;border-radius:16px;padding:18px 20px;box-shadow:0 8px 22px -14px rgba(28,37,65,.35)}
.box b{display:block;font:700 22px/1.2 "New York",Georgia,serif}
.box .k{display:inline-block;font-size:13px;font-weight:600;color:#7a5200;background:#fdf0d3;border-radius:99px;padding:2px 9px;margin-top:6px}
.box ul{list-style:none;padding:0;margin-top:12px}
.box li{font-size:15.5px;color:#3a4566;padding:4px 0 4px 16px;position:relative}
.box li:before{content:"";position:absolute;left:0;top:11px;width:7px;height:7px;border-radius:50%;background:#f4a926}
.web{background:#efe7d6;border-style:dashed}
.core{border:2.5px solid #0f766e;background:#fff}
.core b{color:#0f766e}
.ink{background:#1c2541;border-color:#1c2541;color:#fff}.ink b{color:#fff}.ink li{color:#d9deea}
.arrow{display:flex;flex-direction:column;align-items:center;justify-content:center;min-width:96px;padding:0 6px;color:#5d6478;font-size:13.5px;text-align:center}
.arrow svg{margin:4px 0}
.under{display:flex;gap:18px;margin-top:16px}
.mini{flex:1;background:#fff;border:1.5px solid #e4dccb;border-radius:14px;padding:14px 18px;font-size:15px;color:#3a4566}
.mini b{font:700 18px "New York",Georgia,serif;color:#1c2541;margin-right:8px}
.life{display:grid;grid-template-columns:auto auto auto auto auto auto auto 1fr;align-items:center}
.arch{display:grid;grid-template-columns:1fr 132px 1.3fr 84px 1.05fr 84px 1.15fr;row-gap:16px;align-items:stretch}
.arch .arrow{min-width:0}
.step{background:#fff;border:1.5px solid #e4dccb;border-radius:14px;padding:14px 16px;width:172px}
.step b{display:block;font:700 20px "New York",Georgia,serif}
.step span{font-size:14px;color:#5d6478}
.state{border-radius:99px;padding:14px 26px;font-weight:700;font-size:19px;white-space:nowrap;border:2px solid}
.pend{background:#fdf0d3;border-color:#f4a926;color:#7a5200}
.ok{background:#d6f1ec;border-color:#0f766e;color:#0b5f58}
.bad{background:#fde4e6;border-color:#b4233a;color:#b4233a}
.ban{background:#b4233a;border-color:#b4233a;color:#fff}
.cx{background:#efece6;border-color:#c8c2b6;color:#6b6a66}
.branches{display:flex;flex-direction:column;gap:22px;padding-left:8px;border-left:3px solid #1c2541;margin-left:4px}
.br{display:flex;align-items:center;gap:12px}
.lab{font-size:14.5px;color:#3a4566;background:#fff;border:1px solid #e4dccb;border-radius:8px;padding:6px 10px;white-space:nowrap}
.foot{margin-top:34px;font-size:16px;color:#5d6478;border-top:1.5px solid #e4dccb;padding-top:16px}
"""

ARROW = '<svg width="70" height="16" viewBox="0 0 70 16"><path d="M2 8h58" stroke="#1c2541" stroke-width="2.5"/><path d="M58 2l9 6-9 6z" fill="#1c2541"/></svg>'
SARROW = '<svg width="34" height="16" viewBox="0 0 34 16"><path d="M0 8h24" stroke="#1c2541" stroke-width="2.5"/><path d="M22 2l9 6-9 6z" fill="#1c2541"/></svg>'


def ul(items):
    return "<ul>" + "".join(f"<li>{i}</li>" for i in items) + "</ul>"


def page(t):
    spines = "".join(f'<i style="height:{h}px;background:{c}"></i>' for h, c in
                     [(34, "#0f766e"), (44, "#e85d4a"), (30, "#f4a926"), (48, "#3d5a98"), (38, "#7b4fa0")])
    return f"""<!DOCTYPE html><html lang="{t["lang"]}"><head><meta charset="utf-8"><style>{CSS}</style></head><body>
<div class="spines">{spines}</div>
<h1>{t['title']}</h1><p class="sub">{t['sub']}</p>

<h2>{t['arch']}</h2>
<div class="arch">
 <div class="box web"><b>{t['web']}</b>{ul(t['web_l'])}</div>
 <div class="arrow">{ARROW}{t['port']}</div>
 <div class="box core"><b>{t['core']}</b><span class="k">{t['core_k']}</span>{ul(t['core_l'])}</div>
 <div class="arrow">{ARROW}</div>
 <div class="box"><b>{t['store']}</b><span class="k">{t['store_k']}</span>{ul(t['store_l'])}</div>
 <div class="arrow">{ARROW}</div>
 <div class="box ink"><b>{t['ui']}</b>{ul(t['ui_l'])}</div>
 <div style="grid-column:3" class="mini"><b>{t['disk']}</b>{t['disk_k']}</div>
 <div style="grid-column:5 / span 3" class="mini"><b>{t['tests']}</b>{' · '.join(t['tests_l'])}</div>
</div>

<h2>{t['life']}</h2>
<div class="life">
 <div class="step"><b>{t['s1']}</b><span>{t['s1k']}</span></div><div class="arrow" style="min-width:48px">{SARROW}</div>
 <div class="step"><b>{t['s2']}</b><span>{t['s2k']}</span></div><div class="arrow" style="min-width:48px">{SARROW}</div>
 <div class="step"><b>{t['s3']}</b><span>{t['s3k']}</span></div><div class="arrow" style="min-width:48px">{SARROW}</div>
 <div class="state pend">{t['pend']}</div>
 <div class="branches" style="margin-left:26px">
  <div class="br">{SARROW}<span class="lab">{t['b1']}</span>{SARROW}<span class="state ok">{t['st1']}</span></div>
  <div class="br">{SARROW}<span class="lab">{t['b2']}</span>{SARROW}<span class="state bad">{t['st2']}</span>{SARROW}<span class="lab">{t['b2b']}</span>{SARROW}<span class="state ban">{t['st2b']}</span></div>
  <div class="br">{SARROW}<span class="lab">{t['b3']}</span>{SARROW}<span class="state cx">{t['st3']}</span><span class="lab" style="border:0;background:none;color:#5d6478">{t['st3k']}</span></div>
 </div>
</div>
<p class="foot">{t['foot']}</p>
</body></html>"""


out = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "docs")
out.mkdir(parents=True, exist_ok=True)
for lang, t in T.items():
    (out / f"workflow-{lang}.html").write_text(page(t), encoding="utf-8")
print("ok")
