# xcodegen drops DEVELOPMENT_TEAM from the Anchor and AnchorWidgets targets and writes empty
# DevelopmentTeam entries; this puts the team back. Run from the repo root after `xcodegen generate`.
# Idempotent: a config that already has DEVELOPMENT_TEAM is left alone.
import re
p='Anchor.xcodeproj/project.pbxproj'
s=open(p).read()
s=re.sub(r'\n\t+DevelopmentTeam = "";','',s)
n=0
def fix(m):
    global n
    b=m.group(0)
    if ('INFOPLIST_FILE = Anchor/Info.plist;' in b or 'INFOPLIST_FILE = AnchorWidgets/Info.plist;' in b) and 'DEVELOPMENT_TEAM' not in b:
        b=b.replace('\t\t\t\tGENERATE_INFOPLIST_FILE = YES;\n','\t\t\t\tDEVELOPMENT_TEAM = PT666Q93MX;\n\t\t\t\tGENERATE_INFOPLIST_FILE = YES;\n',1)
        n+=1
    return b
s=re.sub(r'isa = XCBuildConfiguration;.*?name = \w+;',fix,s,flags=re.S)
print(n)
open(p,'w').write(s)
