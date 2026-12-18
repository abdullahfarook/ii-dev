"""Mock of NectarLink's /v1/notifications API with groups, Live Updates, one-time codes, replies. Records every POST in the log file given as argv[1]. Run it with NECTARLINK_DATA pointing at a folder holding api-token.json {"port":53399,"token":"<64 chars>"}."""
import json, sys, time, threading, copy
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs
PORT=53399; LOG=sys.argv[1]
DEV="mockdevice0000000000000000000000000000000000000000000000000000"
now=int(time.time()*1000)
def n(key,app,name,title,text,**k):
    d=dict(deviceId=DEV,deviceName="Mock Phone",key=key,app=app,appName=name,title=title,text=text,sub="",when=now-60000,iconUrl="",imageUrl="",
      actions=[],replyAction="",replyLabel="",silent=False,ongoing=False,replies=[],otpCode="",live=None,conversation=None,
      groupCount=1,groupIndex=0,groupExpanded=False,groupSummary="")
    d.update(k); return d
ITEMS=[
 n("live1","com.ride","Rides","Driver arriving","Toyota Corolla · 4 min",when=now-120000,live=dict(progress=60,max=100,indeterminate=False,chip="4 min",segments=[],points=[],chronometer=True,countdown=True,when=now+240000),ongoing=True),
 n("wa1","com.whatsapp","WhatsApp","Avengers Doomsday (8 messages)","Nasik: Abto lahore nh jarha",conversation=dict(title="Avengers Doomsday"),when=now-5000,replyAction="0",replyLabel="Reply",actions=[dict(id="1",title="Mark as read")],replies=[dict(text="On my way",pending=False)]),
 n("g1","com.google","Google","How-To Geek","I'm tired of AI companies calling their models open source when they aren't",when=now-3600000,actions=[dict(id="a",title="Interested"),dict(id="b",title="Not interested")]),
 n("m1","com.samsung.android.messaging","Messages","JazzCash","Use code 481516 to confirm. Muft Rs 80 ke liye tayar?",when=now-900000,otpCode="481516"),
 n("t1","com.telegram","Telegram","Ali","hey",when=now-300000,groupCount=3,groupIndex=0,groupSummary="Sara · Group chat",replyAction="r",replyLabel="Reply"),
]
EXTRA=[ n("t2","com.telegram","Telegram","Sara","call me",when=now-400000,groupCount=3,groupIndex=1,groupExpanded=True),
        n("t3","com.telegram","Telegram","Group chat","3 new messages",when=now-500000,groupCount=3,groupIndex=2,groupExpanded=True)]
STATE=dict(rev=1,expanded=False,items=copy.deepcopy(ITEMS),undo="",last=[],rules={"com.whatsapp":"show","com.telegram":"show","com.google":"show"})
LOCK=threading.Condition()
# ---- chat: notes and files (timestamps in seconds, oldest first), like /v1/chat ----
import os, zlib, struct
def _png(path,w=320,h=200):
    raw=b"".join(b"\x00"+bytes((int(255*x/w),int(255*y/h),160) [i%3] for x in range(w) for i in range(3)) for y in range(h))
    def ch(t,d): c=struct.pack(">I",len(d))+t+d; return c+struct.pack(">I",zlib.crc32(t+d)&0xffffffff)
    open(path,"wb").write(b"\x89PNG\r\n\x1a\n"+ch(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+ch(b"IDAT",zlib.compress(raw))+ch(b"IEND",b""))
PIC=os.path.join(os.path.dirname(os.path.abspath(LOG)),"mock","pic.png")
try: os.makedirs(os.path.dirname(PIC),exist_ok=True); _png(PIC)
except Exception: pass
_t=int(time.time())
def note(i,text,incoming,ago): return dict(entryId=str(i),kind="note",noteId="n%d"%i,text=text,incoming=incoming,timestamp=_t-ago,title="",size="",thumbUrl="",media="",mediaUrl="",path="",itemCount=1,canOpen=False)
CHAT=dict(rev=1,next=100,items=[
 note(1,"hi",True,86400*3),
 note(2,"Can you open the doc I sent yesterday?",True,86400*3-60),
 dict(entryId="50",kind="file",noteId="",text="",incoming=False,timestamp=_t-86400*2,title="ico.png",size="8 KB",thumbUrl="",media="image",mediaUrl="file://"+PIC,path=PIC,itemCount=1,canOpen=True),
 dict(entryId="51",kind="file",noteId="",text="",incoming=True,timestamp=_t-86400*2+30,title="Screenshot_20261111_125011_Facebook.jpg",size="324 KB",thumbUrl="",media="",mediaUrl="",path="/tmp/none.jpg",itemCount=1,canOpen=True),
 note(3,"hi",False,86400+3600),
 note(4,"A longer note to see how the bubble wraps when the text does not fit on one line of the panel, with a second sentence.",False,7200),
 note(5,"Got it, thanks!",True,600),
])
def chat_json():
    return dict(ok=True,revision=CHAT["rev"],device=DEV,deviceName="Mock Phone",online=True,supported=True,hasMore=False,items=copy.deepcopy(CHAT["items"]))
def chat_bump():
    with LOCK: CHAT["rev"]+=1; LOCK.notify_all()
def feed():
    items=[]
    for it in STATE["items"]:
        it=copy.deepcopy(it)
        if it["app"]=="com.telegram" and it["groupCount"]>=1 and it["groupIndex"]==0:
            it["groupExpanded"]=STATE["expanded"]
        items.append(it)
        if it["app"]=="com.telegram" and it["groupIndex"]==0 and STATE["expanded"]:
            items+= [copy.deepcopy(e) for e in EXTRA]
    vis=[i for i in items if STATE["rules"].get(i["app"],"show")!="hidden"]
    count=sum(i["groupCount"] for i in vis if i["groupIndex"]==0)
    return dict(ok=True,rev=STATE["rev"],count=count,undoLabel=STATE["undo"],historyEnabled=True,historyCount=6,online={DEV:True},items=vis)
def bump():
    with LOCK: STATE["rev"]+=1; LOCK.notify_all()
class H(BaseHTTPRequestHandler):
    def log_message(self,*a): pass
    def send(self,obj,code=200):
        b=json.dumps(obj).encode(); self.send_response(code); self.send_header("Content-Type","application/json"); self.send_header("Content-Length",str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        u=urlparse(self.path); q=parse_qs(u.query)
        if u.path=="/v1/notifications/feed":
            since=int(q.get("since",["0"])[0]); wait=int(q.get("wait",["0"])[0])
            if wait and since==STATE["rev"]:
                with LOCK: LOCK.wait_for(lambda:STATE["rev"]!=since,timeout=min(wait,55))
            return self.send(feed())
        if u.path=="/v1/chat":
            since=int(q.get("since",["0"])[0]); wait=int(q.get("wait",["0"])[0])
            if wait and since==CHAT["rev"]:
                with LOCK: LOCK.wait_for(lambda:CHAT["rev"]!=since,timeout=min(wait,55))
            return self.send(chat_json())
        if u.path=="/v1/notifications/history":
            qq=(q.get("q",[""])[0]).lower()
            h=[dict(deviceId=DEV,deviceName="Mock Phone",key="h%d"%i,app="com.whatsapp",appName="WhatsApp",title="Old %d"%i,text="dismissed message %d"%i,sub="",when=now-3600000*(i+1),removedAt=now-1000*i,iconUrl="") for i in range(6)]
            h=[x for x in h if not qq or qq in (x["title"]+x["text"]).lower()]
            return self.send(dict(ok=True,rev=STATE["rev"],enabled=True,total=6,items=h))
        if u.path=="/v1/notifications/theme":
            return self.send(dict(ok=True,theme="bloom",seed="blue",colorMode="dark",amoled=False,systemDark=True,wallpaperColors="",phoneColors=""))
        if u.path=="/v1/notifications/rules":
            apps=[dict(app=a,name=nm,icon="",rule=STATE["rules"].get(a,"show")) for a,nm in [("com.google","Google"),("com.telegram","Telegram"),("com.whatsapp","WhatsApp")]]
            return self.send(dict(ok=True,historyEnabled=True,apps=apps))
        if u.path=="/v1/devices":
            return self.send(dict(ok=True,devices=[dict(id=DEV,name="Mock Phone",platform="android",online=True,link="lan",battery=dict(level=77,charging=False))]))
        self.send(dict(ok=False,error="not_found"),404)
    def do_POST(self):
        ln=int(self.headers.get("Content-Length","0")); body=self.rfile.read(ln).decode() if ln else "{}"
        with open(LOG,"a") as f: f.write(json.dumps(dict(path=self.path,body=json.loads(body or "{}")))+"\n")
        p=self.path; b=json.loads(body or "{}")
        if p=="/v1/page":   # upstream's pages API: chats list, then one chat's messages
            t=int(time.time()*1000)
            if b.get("thread"):
                rows=[("Mohsin 2","@~haroon pervez, @Abdullah, @Nasik chiniot Saturday ko 7 bje ka plan krna hai?",False,86400*1000+t%1000),
                      ("Mohsin 2","@Bro k saath mera plan bn gya hai.",False,3600000*5),("Nasik chiniot","Krwa pta",False,3600000*2),
                      ("Nasik chiniot","Abto lahore nh jarha",False,60000*30),("Me","ok, I will come",True,60000*10)]
                items=[dict(id=str(i),title=w,subtitle=x,date=t-ago,outgoing=o) for i,(w,x,o,ago) in enumerate(rows)]
                return self.send(dict(ok=True,items=items,more=False))
            return self.send(dict(ok=True,items=[dict(id="chat:com.whatsapp:Avengers Doomsday",kind="chat",title="Avengers Doomsday",subtitle="x",appName="WhatsApp",date=t,unread=2,reply=True),
                                                  dict(id="chat:com.whatsapp:Bro",kind="chat",title="Bro",subtitle="ok",appName="WhatsApp",date=t,unread=0,reply=True)],more=False))
        if p.startswith("/v1/chat/"):
            if p.endswith("/_incoming"):   # test only: the phone sent a note
                CHAT["next"]+=1; CHAT["items"].append(note(CHAT["next"],b.get("text","incoming"),True,0)); chat_bump(); return self.send(dict(ok=True))
            if p.endswith("/send"):
                if b.get("text","").strip()=="FAIL": return self.send(dict(ok=False,error="not_sent",text=b["text"]),502)
                CHAT["next"]+=1; CHAT["items"].append(note(CHAT["next"],b.get("text",""),False,0))
            elif p.endswith("/edit"):
                for i in CHAT["items"]:
                    if i["noteId"]==b.get("noteId") and not i["incoming"]: i["text"]=b.get("text","")
            elif p.endswith("/delete"):
                CHAT["items"]=[i for i in CHAT["items"] if i["noteId"]!=b.get("noteId")]
            chat_bump(); return self.send(dict(ok=True))
        if p.endswith("/toggle-group"): STATE["expanded"]=not STATE["expanded"]
        elif p.endswith("/dismiss"):
            gone=[i for i in STATE["items"] if i["key"]==b.get("key") and not i["ongoing"]]
            STATE["items"]=[i for i in STATE["items"] if i not in gone]; STATE["last"]=gone; STATE["undo"]="Dismissed from "+(gone[0]["appName"] if gone else "")
        elif p.endswith("/dismiss-group"):
            gone=[i for i in STATE["items"] if i["app"]==b.get("app") and not i["ongoing"]]
            STATE["items"]=[i for i in STATE["items"] if i not in gone]; STATE["last"]=gone; STATE["undo"]="Dismissed %d from %s"%(len(gone),b.get("app"))
        elif p.endswith("/clear") and not p.endswith("/undo/clear"):
            gone=[i for i in STATE["items"] if not i["ongoing"]]
            STATE["items"]=[i for i in STATE["items"] if i["ongoing"]]; STATE["last"]=gone; STATE["undo"]="Dismissed %d notifications"%len(gone)
        elif p.endswith("/undo"):
            STATE["items"]=STATE["last"]+STATE["items"]; STATE["items"].sort(key=lambda i:(not i["live"],-i["when"])); STATE["last"]=[]; STATE["undo"]=""
        elif p.endswith("/undo/clear"): STATE["last"]=[]; STATE["undo"]=""
        elif p.endswith("/rules") and b.get("rule"): STATE["rules"][b["app"]]=b["rule"]
        elif p.endswith("/action") and b.get("reply"):
            for i in STATE["items"]:
                if i["key"]==b["key"]: i["replies"].append(dict(text=b["reply"],pending=False))
        bump(); self.send(dict(ok=True))
ThreadingHTTPServer(("127.0.0.1",PORT),H).serve_forever()
