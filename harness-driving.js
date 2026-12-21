// Harness: the EXACT DrivingEngine.js the app bundles (JavaScriptCore).
// Messy speech cases. Exit 1 on any failure. No real people/numbers.
const E = require("./ios/App/App/DrivingEngine.js");
let pass = 0, fail = 0;
function ok(name, cond, extra) {
  if (cond) { pass++; } else { fail++; console.log("FAIL:", name, extra ? JSON.stringify(extra).slice(0,300) : ""); }
}
function fresh() {
  let s = E.initialState();
  const add = (name, phone, say) => { s = E.handle(s, {type:"addPerson", name, phone, say}).state; };
  add("Jim Ostler", "+1 555 0101", []); add("Jim Smith", "+1 555 0102", []);
  add("Morgan Cole", "+1 555 0103", ["Babes"]); add("Hendrix Cole", "+1 555 0104", []);
  add("Tim Reed", "+1 555 0105", []);
  return s;
}
const say = (s, text, endedBy) => E.handle(s, {type:"utterance", text, endedBy});

// start / people
let s = E.initialState();
let r = E.handle(s, {type:"start"}); ok("no people -> parked, no mic", r.state.mode==="parked" && r.listen===false, r);
s = fresh(); r = E.handle(s, {type:"start"}); s=r.state;
ok("start listens for who", s.mode==="who" && r.listen && /Who are we texting/.test(r.speak));
r = say(s, "Text Jim."); s=r.state;
ok("two Jims asked, never guessed", s.mode==="whichPerson" && /Jim Ostler/.test(r.speak) && /Jim Smith/.test(r.speak), r);
r = say(s, "Ostler"); s=r.state; ok("last name picks Jim Ostler", s.mode==="dictating" && /Jim Ostler/.test(r.speak));
r = say(s, "running ten minutes late the highway is awful I'm done"); s=r.state;
ok("I'm done stripped, menu spoken", s.mode==="menu" && !/done/i.test(s.current.text) && /Professional/.test(r.speak), s.current);
ok("dictation tidied", s.current.text === "Running ten minutes late the highway is awful.", s.current);

// mid-sentence commands never fire
s = fresh(); s = E.handle(s,{type:"start"}).state; s = say(s,"text Morgan").state;
r = say(s, "tell him to send it tomorrow and scrap it if he can't I'm done"); s=r.state;
ok("'send it' inside a message is words, not a command", s.mode==="menu" && /send it tomorrow/.test(s.current.text) && s.queue.length===0, s.current);
r = say(s, "I think we should send it tomorrow maybe"); s=r.state;
ok("rambling in menu queues nothing", s.mode==="menu" && s.queue.length===0 && /nothing has been sent/.test(r.speak), r);
ok("stripDone: done mid-sentence kept", E.stripDone("I'm done with the old roof").done===false);
ok("stripDone: curly apostrophe", E.stripDone("see you at six I’m done").text==="see you at six");
ok("stripDone: 'im done' no apostrophe", E.stripDone("see you im done!").done===true);

// alias, fuzzy limits, learned
s = fresh(); s = E.handle(s,{type:"start"}).state;
r = say(s, "text Babes"); ok("alias Babes -> Morgan", /Morgan Cole/.test(r.speak), r);
s = fresh(); s = E.handle(s,{type:"start"}).state;
r = say(s, "text Tim"); ok("Tim is Tim, never Jim", /Tim Reed/.test(r.speak), r);
s = fresh(); s = E.handle(s,{type:"start"}).state;
r = say(s, "text Morgam"); ok("long-name one-letter mishear matches Morgan", /Morgan Cole/.test(r.speak), r);
s = fresh(); s = E.handle(s,{type:"start"}).state;
r = say(s, "text Zorblax"); s=r.state;
ok("unknown person: honest, still listening", s.mode==="who" && /don't have that person/.test(r.speak));

// tones + original + numbers
s = fresh(); s = E.handle(s,{type:"start"}).state; s = say(s,"text Morgan").state;
s = say(s,"um I'm gonna be 20 minutes late thanks I'm done").state;
r = say(s,"Professional"); s=r.state;
ok("professional read back, number kept", /20/.test(s.current.text) && r.speak.includes(s.current.text) && !/gonna/.test(s.current.text), s.current);
r = say(s,"original"); s=r.state; ok("original recoverable by voice", /gonna/.test(s.current.text), s.current);
r = say(s,"make it heartfelt"); s=r.state; ok("heartfelt shapes + reads back", /Thinking of you/.test(s.current.text) && r.speak.includes(s.current.text));
s = say(s,"original").state; r = say(s,"Bold"); s=r.state; ok("bold stands up", /!$/.test(s.current.text), s.current);
r = say(s,"read it back to me"); ok("read-back names the person", /To Morgan Cole:/.test(r.speak));

// fix a word: single, double, two-try cap, learned
s = fresh(); s = E.handle(s,{type:"start"}).state; s = say(s,"text Morgan").state;
s = say(s,"pick up Hendricks at six I'm done").state;
s = say(s,"fix one particular word").state; ok("fix asks wrong word", s.mode==="fixWrong");
r = say(s,"Hendricks"); s=r.state; ok("fix asks right word", s.mode==="fixRight");
r = say(s,"Hendrix"); s=r.state;
ok("word fixed + sentence read back", /Hendrix at six/.test(s.current.text) && r.speak.includes(s.current.text), s.current);
s = say(s,"scrap it").state; s = say(s,"text Morgan").state;
s = say(s,"Hendricks is asleep I'm done").state;
ok("learned fix applied next dictation", /^Hendrix is asleep/.test(s.current.text), s.current);
s = fresh(); s = E.handle(s,{type:"start"}).state; s = say(s,"text Morgan").state;
s = say(s,"the truck is by the truck I'm done").state;
s = say(s,"fix a word").state; r = say(s,"truck"); s=r.state;
ok("word twice -> which one", s.mode==="fixWhich", r);
s = say(s,"two").state; r = say(s,"church"); s=r.state;
ok("second occurrence only replaced", s.current.text==="The truck is by the church.", s.current);
s = say(s,"fix a word").state; s = say(s,"zebra").state; r = say(s,"giraffe"); s=r.state;
ok("two failed tries = back to menu, no loop at speed", s.mode==="menu" && /Two tries/.test(r.speak), r);

// whole-screen queue: the honest Road 1 ending
s = fresh(); s = E.handle(s,{type:"start"}).state; s = say(s,"text Morgan").state;
s = say(s,"home by seven I'm done").state;
r = say(s,"send it"); s=r.state;
ok("send it -> whole-screen confirm, NOT sent", s.mode==="confirm" && s.queue.length===0 && /Tap anywhere/.test(r.speak) && /parked/.test(r.speak), r);
ok("confirm never claims sent", !/\bsent\b/i.test(r.speak.replace("sends","")), r.speak);
r = say(s,"cancel"); s=r.state; ok("voice cancel from confirm", s.mode==="menu" && s.queue.length===0);
s = say(s,"send it").state;
r = E.handle(s,{type:"tapWhole"}); s=r.state;
ok("one tap anywhere queues", s.queue.length===1 && s.queue[0].text==="Home by seven." && s.mode==="who", s.queue);
ok("queued line is honest", /Queued for Morgan\. It sends from your number when you're parked/.test(r.speak), r.speak);
r = E.handle(s,{type:"tapWhole"}); ok("stray tap outside confirm does nothing", r.state.queue.length===1);
r = say(s,"what's queued?"); s=r.state; ok("what's queued spoken", /1 message queued: Morgan/.test(r.speak), r.speak);
r = say(s,"I'm parked"); s=r.state; ok("I'm parked -> parked, mic off", s.mode==="parked" && r.listen===false);
const qid = s.queue[0].id;
r = E.handle(s,{type:"sentParked", id:qid}); s=r.state;
ok("only Apple's sent removes from queue", s.queue.length===0 && s.counts.sentParked===1);

// scrap/undo, add more, silence, help strip, stop
s = fresh(); s = E.handle(s,{type:"start"}).state; s = say(s,"text Morgan").state;
s = say(s,"first part I'm done").state; s = say(s,"add more").state;
r = say(s,"and bring the guitar", "silence"); s=r.state;
ok("add more + silence ending named", /guitar/.test(s.current.text) && /went quiet/.test(r.speak), s.current);
s = say(s,"scrap it").state; ok("scrapped", s.mode==="who" && !s.current);
r = say(s,"undo"); s=r.state; ok("undo brings it back", s.mode==="menu" && /guitar/.test(s.current.text));
r = say(s,"hide commands"); s=r.state; ok("strip hides", s.strip===false);
r = say(s,"help"); s=r.state; ok("Help brings strip back + speaks commands", s.strip===true && /I'm done/.test(r.speak));
r = say(s,"stop listening"); s=r.state; ok("stop listening kills mic", s.mode==="stopped" && r.listen===false);

// empty / noise
s = fresh(); s = E.handle(s,{type:"start"}).state; s = say(s,"text Morgan").state;
r = say(s,"I'm done"); s=r.state; ok("empty dictation reprompts, no menu", s.mode==="dictating", r);
r = say(s,"stop listening"); s=r.state; ok("stop listening mid-dictation (whole chunk)", s.mode==="stopped");

// bare counts only
const kinds = Object.keys(s.counts);
ok("counts are kinds only, no words/names/numbers", kinds.every(k=>/^[a-zA-Z_]+$/.test(k)) && !JSON.stringify(s.counts).includes("Morgan"), s.counts);
// duplicate person / persistence shape
s = fresh(); const n = s.people.length;
s = E.handle(s,{type:"addPerson",name:"Morgan Again",phone:"+1 555 0103"}).state;
ok("duplicate number not added twice", s.people.length===n);
ok("state survives JSON round-trip (saved phone state)", JSON.parse(JSON.stringify(s)).people.length===n);

// VoicePerfect polish in the driving chain (Dec 21, 2026): dedupe + think/thank
ok("polish: think you -> thank you by context", E.tidy("I just want to think you for the the ride") === "I just want to thank you for the ride.", E.tidy("I just want to think you for the the ride"));
ok("polish: sentence-start think you", E.tidy("think you so much for everything") === "Thank you so much for everything.", E.tidy("think you so much for everything"));
ok("polish: a real 'I think you' is never touched", E.tidy("I think you should come with us") === "I think you should come with us.", E.tidy("I think you should come with us"));
ok("polish: repeated pair collapses", E.tidy("thank you thank you for coming") === "Thank you for coming.", E.tidy("thank you thank you for coming"));
ok("polish: stutter words collapse", E.tidy("the the meeting is at at six") === "The meeting is at six.", E.tidy("the the meeting is at at six"));
ok("polish: I I am am", E.tidy("I I am am running late") === "I am running late.", E.tidy("I I am am running late"));
ok("polish: meant doubles survive", E.tidy("no no that is not what I said") === "No no that is not what I said." && E.tidy("I had had enough") === "I had had enough.");
ok("polish: triple stutter -> double at most", E.tidy("no no no wait") === "No no wait.", E.tidy("no no no wait"));
s = fresh(); s = E.handle(s,{type:"start"}).state; s = say(s,"text Morgan").state;
s = say(s,"I just want to think you for the the ride I'm done").state;
ok("polish: full chain dictation lands clean", s.mode==="menu" && s.current.text === "I just want to thank you for the ride.", s.current);

console.log(`\nDrivingEngine harness: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
