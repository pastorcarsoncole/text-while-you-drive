// DrivingEngine.js — Text While You Drive Legally (Drive Queue, Road 1)
// (Family name through Dec 2026: VoicePerfect Driving. Carson's name
// for the app, settled Dec 19, 2026: Text While You Drive Legally.)
// The ONE command engine. The iOS app runs this exact file through
// JavaScriptCore; the harness (harness-driving.js) runs this exact
// file in Node. No mirror, no second copy to drift.
//
// HONEST WALL (locked Dec 10, 2026): Apple will not let any app read
// incoming SMS/iMessage, silently send from your number, or cover
// Apple's Send button. So in motion this engine QUEUES — Carson's
// whole-screen tap is the one-touch queue confirm — and parked, one
// big button per message opens Apple's own pre-filled sheet where
// the driver taps Apple's Send. Nothing here ever claims a queued
// message was sent. Alberta AR 113/2011: mounted, not held, voice
// or one touch; a red light is still driving; careless driving sits
// over everything. Never "legal", never ticket-proof.
//
// Laws: nothing queues unconfirmed; commands fire only as a whole
// spoken chunk, never mid-sentence; mic closes while the app speaks
// (Swift side); two failed fix tries max in motion; bare counts only
// (event kinds, never words, names, or numbers in counts).

"use strict";

function initialState() {
  return {
    mode: "parked",            // parked|who|whichPerson|dictating|menu|fixWrong|fixWhich|fixRight|confirm|stopped
    people: [],                // {id,name,phone,say:[aliases]}
    queue: [],                 // {id,personId,name,phone,text}
    current: null,             // {personId,text,original}
    candidates: [],
    fix: null,                 // {wrong,tries,occurrence}
    scrapped: null,
    strip: true,               // small command strip on screen
    learned: {},               // heard-name -> personId (on this phone only)
    wordFixes: {},             // wrong -> right, learned from Fix a word
    counts: {},                // BARE counts: kinds only
    seq: 0
  };
}

var MENU = "Professional, Heartfelt, Bold, Read it back, Fix a word, Scrap it, or Send it.";
var COMMANDS = ["Text Jim", "I'm done", "Professional", "Heartfelt", "Bold",
  "Read it back", "Fix a word", "Scrap it", "Send it", "Add more",
  "What's queued?", "I'm parked", "Help", "Stop listening"];

function norm(s) {
  return String(s || "").toLowerCase().replace(/[’‘]/g, "'")
    .replace(/[.,!?;:"“”()]/g, " ").replace(/\s+/g, " ").trim();
}
function bare(s) { return norm(s).replace(/'/g, ""); }
function firstName(name) { return String(name || "").trim().split(/\s+/)[0] || ""; }
function person(s, id) { return s.people.filter(function (p) { return p.id === id; })[0] || null; }
function count(s, kind) { s.counts[kind] = (s.counts[kind] || 0) + 1; }
function out(s, speak, listen) {
  return { state: s, speak: speak || "", listen: listen !== false && s.mode !== "parked" && s.mode !== "stopped" };
}

// "I'm done" only counts at the END of the dictation. "I'm done with
// the old roof, tell him that" is a message, not a command.
function stripDone(text) {
  var t = String(text || "").trim();
  var m = t.match(/(^|[\s.,!?;:])(i['’]?m done|i am done|im done|i['’]?m finished|that['’]?s it i['’]?m done)\s*[.!]?\s*$/i);
  if (!m) return { done: false, text: t };
  return { done: true, text: t.slice(0, m.index).replace(/[\s,;:]+$/, "").trim() };
}

// VoicePerfect polish, carried into the driving chain (Dec 21, 2026):
// the recognizer's two favourite stumbles, fixed by context, never by
// guessing. (1) "think you" is almost always "thank you" misheard —
// fixed only where the sentence around it says so; a real "I think
// you should…" is never touched. (2) Stutter repeats the recognizer
// stacks up ("the the", "thank you thank you", "I I") collapse to one;
// real doubles a speaker means ("had had", "that that", "no no")
// survive — the polish is conservative on purpose: it may miss a
// stumble, it must never eat a word the driver said on purpose.
function thinkThank(t) {
  t = t.replace(/\bthink you(?=\s+(for|so much|very much)\b)/gi, "thank you");
  t = t.replace(/\b(to|say|said|saying|just|please|really|want|wanted|like|going to|have to|need to|meant to)\s+think you\b/gi,
    function (_, a) { return a + " thank you"; });
  t = t.replace(/(^|[.!?]\s+)think you\b/gi, function (_, a) { return a + "thank you"; });
  return t;
}
var DEDUPE_ALWAYS = { "the": 1, "a": 1, "an": 1, "i": 1, "you": 1, "he": 1, "she": 1,
  "it": 1, "we": 1, "they": 1, "is": 1, "are": 1, "was": 1, "were": 1, "am": 1,
  "to": 1, "of": 1, "and": 1, "in": 1, "on": 1, "at": 1, "for": 1, "my": 1, "me": 1 };
var DEDUPE_NEVER = { "had": 1, "that": 1 };   // "had had", "that that" are real English
function dedupeRun(seg) {
  var raw = seg.split(/\s+/).filter(Boolean);
  var clean = raw.map(function (w) { return w.toLowerCase().replace(/[^a-z0-9']/g, ""); });
  var out = [], outClean = [];
  for (var i = 0; i < raw.length; i++) {
    var w = clean[i];
    var prev = outClean[outClean.length - 1];
    // repeated two-word pair: "thank you thank you", "i want i want"
    if (outClean.length >= 2 && i + 1 < raw.length) {
      var a1 = outClean[outClean.length - 2], a2 = prev, b2 = clean[i + 1];
      if (w && w === a1 && b2 === a2 && w !== a2) { i++; continue; }
    }
    if (w && prev === w && !DEDUPE_NEVER[w]) {
      var run = 1;
      for (var j = outClean.length - 1; j >= 0 && outClean[j] === w; j--) run++;
      // Stutter words collapse at the first repeat; any word collapses
      // at the third. A plain double ("no no", "very very") may be
      // emphasis the driver meant, so it stands.
      if (DEDUPE_ALWAYS[w] || run >= 3) continue;
    }
    out.push(raw[i]); outClean.push(w);
  }
  return out.join(" ");
}
function dedupe(t) {
  var parts = String(t).split(/([.!?]+\s+)/);
  for (var i = 0; i < parts.length; i += 2) parts[i] = dedupeRun(parts[i]);
  return parts.join("");
}

function tidy(t) {
  t = String(t || "").replace(/\s+/g, " ").replace(/ +([,.!?;:])/g, "$1").trim();
  if (!t) return t;
  t = dedupe(thinkThank(t));
  t = t.charAt(0).toUpperCase() + t.slice(1);
  t = t.replace(/([.!?]\s+)([a-z])/g, function (_, a, b) { return a + b.toUpperCase(); });
  t = t.replace(/\bi\b/g, "I").replace(/\bi'm\b/gi, "I'm").replace(/\bi'll\b/gi, "I'll");
  if (!/[.!?]$/.test(t)) t += ".";
  return t;
}

function applyWordFixes(s, t) {
  Object.keys(s.wordFixes).forEach(function (w) {
    t = t.replace(new RegExp("\\b" + w.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "\\b", "gi"), s.wordFixes[w]);
  });
  return t;
}

// Light on-phone shaping, same honest rules as VoicePerfect: your
// words stay your words, no facts invented, numbers never touched,
// a gutted result is thrown away whole. Not an AI rewrite.
function shape(input, tone, name) {
  var body = tidy(String(input).replace(/’/g, "'"));
  if (!/[A-Za-z0-9]/.test(body)) return null;
  body = body.replace(/\b(um+|uh+|er+)\b[, ]*/gi, "");
  var fn = firstName(name);
  var greeted = /^(hi|hey|hello|dear|good (morning|afternoon|evening))\b/i.test(body) ||
    (fn && body.toLowerCase().indexOf(fn.toLowerCase()) === 0);
  if (tone === "heartfelt") {
    body = body.replace(/\bthank you(?! so much)\b/gi, "thank you so much")
      .replace(/\bthanks\b/gi, "thank you so much")
      .replace(/\blove you(?! so much)\b/gi, "love you so much")
      .replace(/\bmiss you(?! so much)\b/gi, "miss you so much");
    body = tidy(body);
    if (!greeted && fn) body = "Hi " + fn + "! " + body;
    if (!/thinking of you/i.test(body)) body += " Thinking of you. ❤️";
  } else if (tone === "bold") {
    body = body.replace(/\bI think (that )?/gi, "").replace(/\bI feel like /gi, "")
      .replace(/\bI guess (that )?/gi, "").replace(/(^|[.!?] )maybe,? /gi, "$1")
      .replace(/\bkind of /gi, "").replace(/\bsort of /gi, "")
      .replace(/\bwe should\b/gi, "let's").replace(/\bI would like to\b/gi, "I want to");
    body = tidy(body);
    if (/\.$/.test(body) && !/\.\.$/.test(body)) body = body.slice(0, -1) + "!";
  } else if (tone === "professional") {
    var map = { "i'm": "I am", "i'll": "I will", "i've": "I have", "can't": "cannot",
      "won't": "will not", "don't": "do not", "doesn't": "does not", "didn't": "did not",
      "isn't": "is not", "aren't": "are not", "we're": "we are", "we'll": "we will",
      "you're": "you are", "gonna": "going to", "wanna": "want to", "gotta": "have to",
      "yeah": "yes", "yep": "yes", "thanks": "thank you", "ok": "okay" };
    Object.keys(map).forEach(function (k) {
      body = body.replace(new RegExp("\\b" + k.replace("'", "'") + "\\b", "gi"), map[k]);
    });
    body = body.replace(/^(hi|hey)\b/i, "Hello").replace(/!/g, ".");
    body = tidy(body);
    if (!greeted && fn) body = "Hello " + fn + ". " + body;
    if (!/thank you/i.test(body)) body += " Thank you.";
  } else return null;
  var said = String(input).split(/\s+/).filter(Boolean).length;
  var kept = body.split(/\s+/).filter(Boolean).length;
  if (!body || kept < said * 0.4 ||
      String(input).replace(/\D/g, "") !== body.replace(/\D/g, "")) return null;
  return body;
}

function levenshtein(a, b) {
  var d = [], i, j;
  for (i = 0; i <= a.length; i++) d[i] = [i];
  for (j = 0; j <= b.length; j++) d[0][j] = j;
  for (i = 1; i <= a.length; i++) for (j = 1; j <= b.length; j++)
    d[i][j] = Math.min(d[i-1][j]+1, d[i][j-1]+1, d[i-1][j-1] + (a[i-1] === b[j-1] ? 0 : 1));
  return d[a.length][b.length];
}

// Match a spoken name against the SHORT driving list only. Exact
// first/full/alias/learned wins; fuzzy only for longer names, never
// Jim-vs-Tim. Ambiguity is asked aloud, never guessed.
function matchPeople(s, heard) {
  var h = bare(heard);
  if (!h) return [];
  if (s.learned[h] && person(s, s.learned[h])) return [person(s, s.learned[h])];
  var exact = s.people.filter(function (p) {
    var names = [p.name, firstName(p.name)].concat(p.say || []);
    return names.some(function (n) { return bare(n) === h; });
  });
  if (exact.length) return exact;
  var starts = s.people.filter(function (p) { return bare(p.name).indexOf(h + " ") === 0; });
  if (starts.length) return starts;
  if (h.length >= 5) {
    var near = s.people.filter(function (p) {
      return [p.name, firstName(p.name)].concat(p.say || [])
        .some(function (n) { return levenshtein(bare(n), h) <= 1; });
    });
    if (near.length === 1) return near;
  }
  return [];
}

function commandOf(text) {
  var b = bare(text).replace(/^(please|ok|okay|now)\s+/, "").replace(/\s+please$/, "");
  var table = {
    "professional": "professional", "make it professional": "professional", "add professionalism": "professional",
    "heartfelt": "heartfelt", "make it heartfelt": "heartfelt",
    "bold": "bold", "make it bold": "bold",
    "read it back": "readback", "read it back to me": "readback", "read that back": "readback", "again": "readback",
    "fix a word": "fix", "fix one particular word": "fix", "fix one word": "fix", "fix it": "fix",
    "scrap it": "scrap", "scrap that": "scrap", "throw it away": "scrap", "cancel it": "scrap",
    "send it": "send", "queue it": "send", "send": "send",
    "add more": "addmore", "keep going": "addmore",
    "original": "original", "go back to the original": "original", "my own words": "original",
    "help": "help", "commands": "help", "what can i say": "help",
    "hide commands": "hidestrip", "commands off": "hidestrip", "hide the strip": "hidestrip",
    "stop listening": "stop", "stop": "stop",
    "im parked": "parked", "i am parked": "parked", "parked": "parked",
    "whats queued": "queued", "what is queued": "queued", "what have i got queued": "queued",
    "undo": "undo", "bring it back": "undo",
    "keep it": "keep", "leave it": "keep",
    "cancel": "cancel", "back": "cancel"
  };
  return table[b] || null;
}

function queuedLine(s) {
  if (!s.queue.length) return "Nothing queued.";
  return s.queue.length + (s.queue.length === 1 ? " message" : " messages") +
    " queued: " + s.queue.map(function (q) { return firstName(q.name); }).join(", ") +
    ". They send when you're parked.";
}

function handle(s, ev) {
  ev = ev || {};
  if (ev.type === "start") {
    count(s, "start");
    if (!s.people.length) { s.mode = "parked"; return out(s, "Add your driving people first, while you're parked.", false); }
    s.mode = "who";
    return out(s, "Listening. Who are we texting? Say, text, and a name.");
  }
  if (ev.type === "stopListening") { s.mode = "stopped"; count(s, "stopListening"); return out(s, "Stopped listening.", false); }
  if (ev.type === "parked") { s.mode = "parked"; count(s, "parked"); return out(s, queuedLine(s), false); }
  if (ev.type === "addPerson") {
    var name = String(ev.name || "").trim(), phone = String(ev.phone || "").trim();
    if (!name || !phone) return out(s, "", false);
    if (s.people.some(function (p) { return p.phone === phone; })) return out(s, "", false);
    s.people.push({ id: "p" + (++s.seq), name: name, phone: phone, say: ev.say || [] });
    count(s, "personAdded"); return out(s, "", false);
  }
  if (ev.type === "removePerson") {
    s.people = s.people.filter(function (p) { return p.id !== ev.id; }); return out(s, "", false);
  }
  if (ev.type === "setStrip") { s.strip = !!ev.on; return out(s, "", s.mode !== "parked"); }
  if (ev.type === "sentParked") {   // Apple's sheet reported .sent — the ONLY road to "sent"
    s.queue = s.queue.filter(function (q) { return q.id !== ev.id; });
    count(s, "sentParked"); s.mode = "parked"; return out(s, "", false);
  }
  if (ev.type === "dropQueued") {
    s.queue = s.queue.filter(function (q) { return q.id !== ev.id; }); return out(s, "", false);
  }
  if (ev.type === "tapWhole") {
    if (s.mode !== "confirm" || !s.current) return out(s, "");
    var p = person(s, s.current.personId);
    s.queue.push({ id: "q" + (++s.seq), personId: p.id, name: p.name, phone: p.phone, text: s.current.text });
    s.current = null; s.scrapped = null; s.mode = "who"; count(s, "queued");
    return out(s, "Queued for " + firstName(p.name) + ". It sends from your number when you're parked. Who next?");
  }
  if (ev.type !== "utterance") return out(s, "");

  var text = String(ev.text || "").trim();
  var cmd = commandOf(text);

  // Global safety commands, whole-utterance only, never mid-dictation.
  if (s.mode !== "dictating" && s.mode !== "fixWrong" && s.mode !== "fixRight") {
    if (cmd === "stop") { s.mode = "stopped"; count(s, "stopListening"); return out(s, "Stopped listening.", false); }
    if (cmd === "parked") { s.mode = "parked"; count(s, "parked"); return out(s, queuedLine(s), false); }
    if (cmd === "help") { s.strip = true; count(s, "help"); return out(s, "You can say: " + COMMANDS.join(". ") + "."); }
    if (cmd === "hidestrip") { s.strip = false; return out(s, "Commands hidden. Say Help any time to bring them back."); }
    if (cmd === "queued") return out(s, queuedLine(s));
  }

  if (s.mode === "who") {
    if (cmd === "undo" && s.scrapped) {
      s.current = s.scrapped; s.scrapped = null; s.mode = "menu";
      return out(s, "Brought it back. " + s.current.text + " " + MENU);
    }
    var m = bare(text).match(/^(?:text|message|send a (?:text|message) to|write to)\s+(.+)$/);
    var heard = m ? m[1] : bare(text);
    var found = matchPeople(s, heard);
    if (found.length === 1) {
      s.current = { personId: found[0].id, text: "", original: "" };
      s.mode = "dictating"; count(s, "personMatched");
      return out(s, found[0].name + ". Talk your text. Say I'm done when you finish.");
    }
    if (found.length > 1) {
      s.candidates = found.map(function (p) { return p.id; }); s.mode = "whichPerson";
      return out(s, "Which one? " + found.map(function (p, i) { return (i + 1) + ", " + p.name; }).join(". ") + ". Say the last name, or the number.");
    }
    count(s, "personMissed");
    return out(s, "I don't have that person for driving. Say text, and one of your driving people — or add them when you're parked.");
  }

  if (s.mode === "whichPerson") {
    var b = bare(text);
    var nums = { "one": 1, "1": 1, "two": 2, "2": 2, "three": 3, "3": 3, "four": 4, "4": 4 };
    var pick = null;
    if (nums[b] && s.candidates[nums[b] - 1]) pick = person(s, s.candidates[nums[b] - 1]);
    if (!pick) pick = s.candidates.map(function (id) { return person(s, id); })
      .filter(function (p) { return p && (bare(p.name) === b || bare(p.name).split(" ").slice(1).join(" ") === b); })[0] || null;
    if (cmd === "cancel") { s.mode = "who"; s.candidates = []; return out(s, "Okay. Who are we texting?"); }
    if (!pick) return out(s, "Say the last name, or the number. Or say cancel.");
    s.candidates = []; s.current = { personId: pick.id, text: "", original: "" }; s.mode = "dictating";
    return out(s, pick.name + ". Talk your text. Say I'm done when you finish.");
  }

  if (s.mode === "dictating") {
    if (cmd === "stop" && bare(text) === "stop listening") { s.mode = "stopped"; count(s, "stopListening"); return out(s, "Stopped listening. Your words are saved.", false); }
    var d = stripDone(text);
    var said = applyWordFixes(s, d.text);
    if (!said && !s.current.text)
      return out(s, "I didn't catch that. Talk your text, then say I'm done.");
    var joined = tidy((s.current.text ? s.current.text + " " : "") + said);
    s.current.text = joined; s.current.original = joined; s.mode = "menu";
    count(s, ev.endedBy === "silence" ? "dictationSilence" : "dictationDone");
    var who = person(s, s.current.personId);
    return out(s, (ev.endedBy === "silence" ? "You went quiet, so I stopped there. " : "Done. ") +
      "To " + firstName(who.name) + ": " + joined + " " + MENU);
  }

  if (s.mode === "menu") {
    var p2 = person(s, s.current.personId);
    if (cmd === "professional" || cmd === "heartfelt" || cmd === "bold") {
      var shaped = shape(s.current.original || s.current.text, cmd, p2.name);
      if (!shaped) return out(s, "That one wouldn't shape safely, so your words stand exactly as you said them. " + MENU);
      s.current.text = shaped; count(s, "tone_" + cmd);
      return out(s, shaped + " Say Original to go back to your own words, or: " + MENU);
    }
    if (cmd === "original") { s.current.text = s.current.original; return out(s, s.current.text + " " + MENU); }
    if (cmd === "readback") { count(s, "readback"); return out(s, "To " + p2.name + ": " + s.current.text + " " + MENU); }
    if (cmd === "addmore") { s.mode = "dictating"; return out(s, "Go ahead. Say I'm done when you finish."); }
    if (cmd === "fix") { s.fix = { wrong: "", tries: 0, occurrence: 0 }; s.mode = "fixWrong"; return out(s, "What word is wrong?"); }
    if (cmd === "scrap") {
      s.scrapped = s.current; s.current = null; s.mode = "who"; count(s, "scrapped");
      return out(s, "Scrapped. Say undo if that was a mistake. Who are we texting?");
    }
    if (cmd === "send") {
      s.mode = "confirm"; count(s, "confirmShown");
      return out(s, "Tap anywhere on the screen to queue it for " + firstName(p2.name) +
        ". It sends from your number when you're parked. No aiming — the whole screen is the button.");
    }
    if (cmd === "keep") return out(s, s.current.text + " " + MENU);
    count(s, "commandMissed");
    return out(s, "I didn't take that as a command, and nothing has been sent. " + MENU);
  }

  if (s.mode === "fixWrong") {
    var wrong = bare(text).replace(/^(the word|word)\s+/, "").trim();
    var rx = new RegExp("\\b" + wrong.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "\\b", "gi");
    var hits = (s.current.text.match(rx) || []).length;
    if (!wrong || !hits) {
      s.fix.tries++;
      if (s.fix.tries >= 2) { s.mode = "menu"; s.fix = null; return out(s, "Two tries is enough at speed. Keep it, scrap it, or fix it parked. " + MENU); }
      return out(s, "I can't find that word in it. What word is wrong?");
    }
    s.fix.wrong = wrong;
    if (hits > 1) {
      s.mode = "fixWhich";
      return out(s, "That word is in there " + hits + " times. Say one, two" + (hits > 2 ? ", or three" : "") + " — which one?");
    }
    s.fix.occurrence = 1; s.mode = "fixRight";
    return out(s, "What should it be?");
  }

  if (s.mode === "fixWhich") {
    var n = { "one": 1, "1": 1, "first": 1, "two": 2, "2": 2, "second": 2, "three": 3, "3": 3, "third": 3 }[bare(text)];
    if (!n) return out(s, "Say one, two, or three.");
    s.fix.occurrence = n; s.mode = "fixRight";
    return out(s, "What should it be?");
  }

  if (s.mode === "fixRight") {
    var right = String(text).replace(/[.,!?]+$/, "").trim();
    if (!right) return out(s, "What should it be?");
    var seen = 0, target = s.fix.occurrence || 1;
    var rx2 = new RegExp("\\b" + s.fix.wrong.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "\\b", "gi");
    s.current.text = tidy(s.current.text.replace(rx2, function (w) { return (++seen === target) ? right : w; }));
    s.current.original = s.current.text;
    s.wordFixes[s.fix.wrong] = right;   // learned on this phone: names come out right next time
    s.fix = null; s.mode = "menu"; count(s, "wordFixed");
    return out(s, "Fixed, and I'll remember that one. " + s.current.text + " " + MENU);
  }

  if (s.mode === "confirm") {
    if (cmd === "cancel" || cmd === "keep") { s.mode = "menu"; return out(s, "Back to it. Nothing queued. " + MENU); }
    return out(s, "Tap anywhere to queue it, or say cancel.", false);
  }

  return out(s, "", false);
}

// JSON doors for JavaScriptCore (Swift passes strings, never objects).
function drivingInitial() { return JSON.stringify(initialState()); }
function drivingHandle(stateJSON, eventJSON) {
  var s; try { s = JSON.parse(stateJSON); } catch (e) { s = initialState(); }
  var r = handle(s, JSON.parse(eventJSON));
  return JSON.stringify(r);
}
function drivingStripDone(text) { return JSON.stringify(stripDone(text)); }
function drivingCommands() { return JSON.stringify(COMMANDS); }

if (typeof module !== "undefined" && module.exports) {
  module.exports = { initialState, handle, stripDone, shape, tidy, thinkThank, dedupe, matchPeople, commandOf, COMMANDS, MENU };
}
