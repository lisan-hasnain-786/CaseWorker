import subprocess, time, os, sys, json
def osa(s, t=40):
    try:
        r = subprocess.run(["osascript","-e",s],capture_output=True,text=True,timeout=t)
        return (r.stdout.strip() or ("ERR "+r.stderr.strip() if r.returncode else ""))
    except subprocess.TimeoutExpired: return "ERR timeout"

def step(what, action, secs=3):
    """Do something, then collect every different phrase VoiceOver says."""
    out = osa(f'''set heard to {{}}
set was to ""
try
tell application "VoiceOver" to set was to content of last phrase
end try
{action}
repeat {int(secs*8)} times
try
tell application "VoiceOver" to set p to content of last phrase
if p is not was then
set end of heard to p
set was to p
end if
on error e
set end of heard to "ERR " & e
exit repeat
end try
delay 0.1
end repeat
set AppleScript's text item delimiters to " || "
return heard as text''')
    print(f"VO [{what}] {out!r}", flush=True)
    return out

def key(k, mods=""):
    using = " using {"+", ".join(m+" down" for m in mods.split())+"}" if mods else ""
    k = f"key code {k}" if isinstance(k,int) else f'keystroke "{k}"'
    return f'tell application "System Events" to {k}{using}'
DOWN,UP,LEFT,RIGHT,TAB,ESC,RET,SPACE,F3=125,126,123,124,48,53,36,49,99
VO="control option"

def front():
    print("   FOCUS", osa('tell application "System Events"\nset p to first process whose frontmost is true\nset n to name of p\ntry\nset e to value of attribute "AXFocusedUIElement" of p\nreturn n & " / " & (role of e) & " / " & (description of e)\non error m\nreturn n & " / " & m\nend try\nend tell'), flush=True)


def sh(c): 
    r=subprocess.run(c,shell=True,capture_output=True,text=True); print("   $",c[:90],"->",(r.stdout+r.stderr).strip()[:400],flush=True)
def tabs(n,label="Tab"):
    for i in range(n): step(f"{label} {i+1}", key(TAB), 1.6)
def rights(n,label="VO right"):
    for i in range(n): step(f"{label} {i+1}", key(RIGHT,VO), 2)
def openapp(p, s=8): step("open the app", f'do shell script "open " & quoted form of "{p}"', s); front()
DEL=51
which=sys.argv[1]; A=os.path.abspath(sys.argv[2]) if len(sys.argv)>2 else ""

if which in ("oralis","oralis-nav"):
    acc=[{"id":"11111111-1111-4111-8111-111111111111","displayName":"Test Person","emailAddress":"test@example.com","provider":"Gmail","imapHost":"","imapPort":993,"smtpHost":"","smtpPort":587,"useSSL":True,"keychainToken":"","useOAuth":True,"importedFromMailApp":False}]
    sh("defaults write com.oralis.app oralis.accounts -data "+json.dumps(acc).encode().hex())
    sh("defaults write com.oralis.app oralis.onboardingComplete -bool true")
    if which.endswith("nav"): sh("defaults write com.oralis.app AppleKeyboardUIMode -int 2")
    openapp(A,10)
    step("escape anything asked at launch", key(ESC), 3); front()
    tabs(14,"Talk screen, Tab"); osa('tell application "System Events" to tell process "Oralis" to set focused of (first text field of entire contents of window 1) to true'); front()
    step("type a message", key("hello"), 1.5); step("send it", key(RET), 8); front()
    tabs(3,"after the answer, Tab")
    front()
    for i in range(3): step(f"conversation up {i+1}", key(UP), 2)
    for i in range(3): step(f"conversation down {i+1}", key(DOWN), 2)
    step("conversation, Tab", key(TAB), 2); front()
    step("Command-comma, settings", key(",","command"), 4); front()
    tabs(3,"Settings, Tab")
    osa('tell application "System Events" to tell process "Oralis" to select row 2 of outline 1 of scroll area 1 of group 1 of splitter group 1 of group 1 of window 1')
    step("choose Voice", key(DOWN), 3); front(); tabs(12,"Voice settings, Tab"); step("slider right arrow", key(RIGHT), 3); step("slider right arrow", key(RIGHT), 3)
    step("Shift-Tab", key(TAB,"shift"), 2)
elif which in ("copy","copy-nav"):
    if which.endswith("nav"): sh("defaults write com.example.copyplusplus AppleKeyboardUIMode -int 2")
    openapp(A,6)
    for t in ("alpha one","beta two","gamma three"): sh(f"printf '{t}' | pbcopy"); time.sleep(1.2)
    step("Control-Shift-V", key("v","control shift"), 4); front()
    step("down", key(DOWN), 2); step("down", key(DOWN), 2); step("up", key(UP), 2)
    step("Command-F", key("f","command"), 2); step("type beta", key("beta"), 3)
    step("return to list", key(RET), 2.5); step("delete", key(DEL), 3); front()
    step("Command-F", key("f","command"), 2); step("clear search", key("a","command"), 1); step("delete search text", key(DEL), 3)
    tabs(7,"History, Tab")
    step("Command-comma", key(",","command"), 4); front()
    tabs(14,"Settings, Tab")
    step("escape", key(ESC), 3); front(); step("escape", key(ESC), 3); front()
    step("Control-Shift-V", key("v","control shift"), 3); step("Return copies", key(RET), 3); sh("pbpaste"); front()
elif which=="vocomeagain":
    openapp(A,7); front()
    step("Finder", 'tell application "Finder" to activate', 3)
    step("say something", key(RIGHT,VO), 3); step("say more", key(RIGHT,VO), 3)
    step("shortcut opens history", key(50,"control command"), 5); front()
    for i in range(3): step(f"up {i+1}", key(UP), 2)
    step("Command-C", key("c","command"), 2); sh("pbpaste")
    step("Command-F", key("f","command"), 3); step("type find", key("a"), 2); step("Command-Delete", key(DEL,"command"), 3); front()
    step("escape", key(ESC), 2); step("top", key(UP,"command"), 2)
    step("Command-comma", key(",","command"), 4); front(); tabs(5,"Settings, Tab")
    step("Command-W", key("w","command"), 3); front(); step("Command-W", key("w","command"), 3); front()
elif which.startswith("caseworker"):
    pass
    openapp(A,8)
    step("Command-N", key("n","command"), 4); front(); step("title", key("Bus pass"), 1.5); tabs(3,"New case, Tab"); step("down arrow opens", key(DOWN), 2); step("down", key(DOWN), 2); step("Return chooses", key(RET), 2.5); tabs(3,"New case, Tab again"); step("Return creates", key(RET), 4); front(); [step("Shift-Tab from the title", key(TAB,"shift"), 2) for _ in range(3)]; [step("Tab back", key(TAB), 2) for _ in range(3)]
    tabs(34,"Case, Tab"); 
    step("Shift-Tab to a step", key(TAB,"shift"), 2)
    for _ in range(26): step("Shift-Tab", key(TAB,"shift"), 1.4)
    tabs(4,"to a step, Tab"); step("Delete the step", key(DEL), 3); step("next step", key(TAB), 2)
    step("Command-L history", key("l","command"), 4); front(); tabs(11,"History panel, Tab"); step("escape", key(ESC), 3); front()
    step("Command-R read whole case", key("r","command"), 4); front(); step("down", key(DOWN), 2); tabs(4,"Page, Tab"); step("escape", key(ESC), 3); front()
    rights(12)
    step("Command-comma my details", key(",","command"), 4); front(); tabs(10,"Details, Tab")
elif which=="eazydesc":
    openapp(A,8)
    step("escape anything at launch", key(ESC), 3); front()
    step("shortcut", key("1","control command shift"), 6); front(); step("escape", key(ESC), 3); front()
    step("menu bar item, Preferences", 'tell application "System Events" to tell process "EazyDesc"\nclick menu bar item 1 of menu bar 2\nend tell', 3)
    for i in range(6): step(f"menu down {i+1}", key(DOWN), 1.5)
    step("escape menu", key(ESC), 2)
    step("Preferences", 'tell application "System Events" to tell process "EazyDesc"\nclick menu bar item 1 of menu bar 2\nclick (first menu item of menu 1 of menu bar item 1 of menu bar 2 whose name contains "Preferences")\nend tell', 4); front()
    for i in range(4): step(f"down {i+1}", key(DOWN), 2)
    tabs(3,"Preferences, Tab"); step("escape", key(ESC), 3); front()
elif which=="spellify":
    sh("printf 'I beleive teh cat sat.' > /tmp/note.txt"); step("TextEdit", 'do shell script "open -a TextEdit /tmp/note.txt"', 6)
    openapp(A,6); step("escape anything at launch", key(ESC), 3); front()
    step("TextEdit", 'tell application "TextEdit" to activate', 3); front()
    step("shortcut", key("s","control command shift"), 8); front()
    step("wait", "delay 3", 1); step("down", key(DOWN), 4); step("up", key(UP), 4); step("down", key(DOWN), 4); tabs(12,"Suggestions, Tab"); step("down in list", key(DOWN), 3); step("up in list", key(UP), 3); print("   ROWS", osa('tell application "System Events" to tell process "Spellify" to get value of static texts of UI elements of rows of table 1 of scroll area 2 of group 1 of window 1')); tabs(5,"on to Accept, Tab"); step("Return", key(RET), 4); front(); sh("osascript -e 'tell application \"TextEdit\" to get text of document 1'")
    step("escape", key(ESC), 3); front()
    step("word list", 'tell application "System Events" to tell process "Spellify"\nclick menu bar item 1 of menu bar 2\ndelay 0.5\nclick (first menu item of menu 1 of menu bar item 1 of menu bar 2 whose name contains "Word List")\nend tell', 4); front()
    step("type word", key("zorblat"), 1.5); step("Return adds", key(RET), 3); tabs(5,"Word list, Tab"); step("Command-W", key("w","command"), 3); front(); step("escape", key(ESC), 3); front()
