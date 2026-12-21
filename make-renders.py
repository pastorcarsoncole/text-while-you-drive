#!/usr/bin/env python3
"""Layout renders from the exact colours/type/words in ContentView.swift,
393x852 pt phone viewport x2. HONEST LABEL: this Linux box has no Xcode or
simulator, so these are layout renders, NOT proof screenshots. Real rendered
screenshots come off the Codemagic Mac / Carson's phone (Design Law s.4).
Also: unique app icon + printable command-card PDF."""
import textwrap, pathlib
from PIL import Image, ImageDraw, ImageFont

R = pathlib.Path.home()/"workspace/voiceperfect-driving"
OUT = R/"renders"; OUT.mkdir(exist_ok=True)
B="/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
N="/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
CAB=(10,15,26); GREEN=(13,158,71); AMBER=(255,184,38); W=(255,255,255)
W,Hh=786,1704  # 393x852 @2x ; W name clash fixed below
WHITE=(255,255,255)
def f(pt,bold=True): return ImageFont.truetype(B if bold else N, int(pt*2))
def ctr(d,y,s,pt,color=WHITE,bold=True,wrap=26,spacing=8):
    lines=[]
    for para in s.split("\n"): lines += textwrap.wrap(para,wrap) or [""]
    for ln in lines:
        fo=f(pt,bold); w=d.textlength(ln,font=fo)
        while w>720 and pt>10: pt-=2; fo=f(pt,bold); w=d.textlength(ln,font=fo)
        d.text(((786-w)/2,y),ln,font=fo,fill=color); y+=pt*2+spacing*2
    return y
def strip(d,y=1360):
    ctr(d,y,"Text Jim  ·  I'm done  ·  Professional  ·  Heartfelt  ·  Bold  ·  Read it back  ·  Fix a word  ·  Scrap it  ·  Send it  ·  I'm parked  ·  Help",15,(160,168,180),wrap=42,spacing=4)
def stopbtn(d):
    d.rounded_rectangle([168,1560,618,1646],32,fill=(196,35,35)); ctr(d,1578,"STOP LISTENING",20,wrap=40)
def screen(name,bg=CAB):
    im=Image.new("RGB",(786,1704),bg); return im,ImageDraw.Draw(im)
def save(im,name): im.save(OUT/name); print(name)

# 1 parked / cold open with queue
im,d=screen("parked"); y=110
for s,pt,c,wrap in [("VoicePerfect",44,WHITE,30),("Driving",44,WHITE,30)]:
    d.text((44,y),s,font=f(pt),fill=c); y+=104
y+=10
for ln in textwrap.wrap("Talk it on the road. Send it parked, from your own number.",34):
    d.text((44,y),ln,font=f(19),fill=(195,202,214)); y+=50
y+=26; d.text((44,y),"READY TO SEND",font=f(17),fill=GREEN); y+=64
d.rounded_rectangle([44,y,742,y+300],36,fill=(28,35,50))
d.text((76,y+30),"Morgan Cole",font=f(24),fill=WHITE)
for i,ln in enumerate(textwrap.wrap("Home by seven. Highway is awful, pray for the drive.",36)):
    d.text((76,y+96+i*48),ln,font=f(19,False),fill=(215,221,232))
d.rounded_rectangle([76,y+206,500,y+278],28,fill=GREEN); d.text((104,y+222),"SEND TO MORGAN",font=f(18),fill=WHITE)
d.text((530,y+224),"Drop it",font=f(17),fill=(235,90,90)); y+=340
for ln in textwrap.wrap("Apple keeps the last tap: the big button opens Apple's own message, filled in, and you tap Apple's Send.",46):
    d.text((44,y),ln,font=f(15,False),fill=(150,158,172)); y+=42
y+=24; d.rounded_rectangle([44,y,742,y+150],44,fill=GREEN); ctr(d,y+38,"START DRIVE",32,wrap=30); y+=200
d.text((44,y),"MY DRIVING PEOPLE",font=f(17),fill=AMBER); y+=66
for nm in ("Jim Ostler","Morgan Cole"):
    d.text((44,y),nm,font=f(22),fill=WHITE); d.text((600,y+8),"Remove",font=f(15),fill=(235,90,90)); y+=72
d.text((44,y+6),"+  ADD A PERSON",font=f(20),fill=AMBER)
save(im,"1-parked-queue.png")

# 2 who
im,d=screen("who"); d.ellipse([367,330,419,382],fill=GREEN)
ctr(d,430,"WHO?",76); ctr(d,650,"Listening. Who are we texting? Say, text, and a name.",28,(230,235,244),wrap=24)
strip(d); stopbtn(d); save(im,"2-who.png")

# 3 dictating (live words)
im,d=screen("talk"); d.ellipse([367,290,419,342],fill=GREEN)
ctr(d,380,"TALK",76); ctr(d,580,"Jim Ostler",34,AMBER)
ctr(d,700,"running ten minutes late the highway is awful start without me",28,(230,235,244),wrap=24)
strip(d); stopbtn(d); save(im,"3-dictating.png")

# 4 menu / read-back state
im,d=screen("menu"); d.ellipse([367,250,419,302],fill=GREEN)
ctr(d,340,"SAY IT",76); ctr(d,540,"Jim Ostler",34,AMBER)
ctr(d,660,"Running ten minutes late. The highway is awful. Start without me.",28,(230,235,244),wrap=24)
ctr(d,980,"Professional · Heartfelt · Bold\nRead it back · Fix a word\nScrap it · Send it",20,AMBER,wrap=40)
strip(d); stopbtn(d); save(im,"4-menu-readback.png")

# 5 whole-screen confirm
im,d=screen("confirm",GREEN)
ctr(d,470,"TAP",84); ctr(d,670,"ANYWHERE",84)
ctr(d,900,"to queue it for Jim Ostler",30,wrap=28)
ctr(d,1040,"It sends from your number when you're parked. Or say \"cancel\".",19,(225,245,232),wrap=36)
save(im,"5-whole-screen-queue.png")

# 6 large-text check: dictating at bigger letters (minimumScaleFactor path)
im,d=screen("big"); d.ellipse([367,240,419,292],fill=GREEN)
ctr(d,320,"TALK",76); ctr(d,520,"Morgan Cole",38,AMBER)
ctr(d,640,"Home by seven. Highway is awful.",40,(235,240,248),wrap=16)
strip(d,1360); stopbtn(d); save(im,"6-large-text.png")

# Unique icon: dark cab, green whole-screen circle, amber road lines, mic bar
im=Image.new("RGB",(1024,1024),CAB); d=ImageDraw.Draw(im)
d.ellipse([132,132,892,892],outline=GREEN,width=54)
d.polygon([(430,892),(512,560),(594,892)],fill=(28,35,50))
for y in (620,720,830): d.rectangle([500,y,524,y+52],fill=AMBER)
d.rounded_rectangle([452,238,572,470],60,fill=WHITE)
d.arc([396,330,628,560],0,180,fill=WHITE,width=30)
d.rectangle([497,540,527,610],fill=WHITE)
icon=R/"ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png"
im.save(icon); im.save(OUT/"icon.png"); print("icon",icon)

# Printable command card PDF (letter, huge type, visor card)
im=Image.new("RGB",(2550,3300),(255,255,255)); d=ImageDraw.Draw(im)
def F(pt,bold=True): return ImageFont.truetype(B if bold else N,int(pt*300/72))
y=180; d.text((200,y),"VoicePerfect Driving",font=F(40),fill=(10,15,26)); y+=210
d.text((200,y),"SAY THIS.",font=F(54),fill=(13,130,60)); y+=300
rows=[('"Text Jim"',"who it's for"),('…talk…  "I\'m done"',"your message"),
('"Professional" · "Heartfelt" · "Bold"',"shaped, then read back to you"),
('"Original"',"your own words again"),('"Read it back"',"hear it"),
('"Fix a word"',"wrong word, then right word"),('"Add more"',"keep talking"),
('"Scrap it"  ·  "Undo"',"gone · brought back"),
('"Send it"',"the WHOLE SCREEN becomes one button —\none tap anywhere queues it"),
('"What\'s queued?"',"the list, spoken"),('"I\'m parked"',"now send them for real"),
('"Help"',"commands back on screen"),('"Stop listening"',"mic off, right now")]
for a,b in rows:
    d.text((200,y),a,font=F(30),fill=(10,15,26)); y+=140
    for ln in b.split("\n"): d.text((240,y),ln,font=F(20,False),fill=(80,88,100)); y+=96
    y+=28
y+=30
for ln in textwrap.wrap("Learn this card parked. Never read it moving. Phone in a mount, plugged in, never in your hand — a red light is still driving, and if it needs your eyes, pull over. Apple keeps the last tap: messages queue on the road and send from your own number when you're parked. Know your province's law; no app can promise a ticket-free drive.",72):
    d.text((200,y),ln,font=F(17,False),fill=(60,68,82)); y+=84
im.save(R/"COMMAND-CARD.pdf",resolution=300); im.save(OUT/"command-card.png"); print("COMMAND-CARD.pdf")
