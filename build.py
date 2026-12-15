from pathlib import Path
from xml.etree import ElementTree as ET
import re
root=Path(__file__).resolve().parent
src=root/'src';dist=root/'dist';dist.mkdir(exist_ok=True)
parts='Shell Catalog Configuration Interface Dyno Audio Chassis Instruments Garage Drive'.split()
body='\n'.join('-- '+n+'\n'+(src/(n+'.luau')).read_text() for n in parts)
mods={p.stem:p.read_text() for p in sorted((src/'modules').glob('*.lua'))}
used=re.findall(r'kernel\.install\("([^"]+)"',body)
assert sorted(used)==sorted(mods),'install each factory exactly once'
sources={'STG-Kernel':(src/'STG-Kernel.lua').read_text(),**mods}
header='''-- STG Tuning Extras V6.1 | STG-Kernel
local pg=game:GetService('Players').LocalPlayer:WaitForChild('PlayerGui')
if pg:FindFirstChild('STG Tuning Extras') then
 warn('Close the existing STG session first.')
 return
end
'''
def build(studio):
 def get(n):
  if studio:return f'require(script:FindFirstChild("{n}"))'
  return '(function()\n'+sources[n]+'\nend)()'
 factories=',\n'.join(f' ["{n}"]={get(n)}' for n in mods)
 return header+'local createKernel='+get('STG-Kernel')+'\nlocal kernel=createKernel({\n'+factories+'\n})\nkernel.start(function()\n'+body+'\nend)\n'
(dist/'STG.client.lua').write_text(build(False),encoding='utf8',newline='\n')
model=ET.Element('roblox',version='4')
def add(parent,kind,name,code):
 item=ET.SubElement(parent,'Item',{'class':kind,'referent':'RBX'+name.replace('-','')})
 props=ET.SubElement(item,'Properties');ET.SubElement(props,'string',name='Name').text=name
 ET.SubElement(props,'ProtectedString',name='Source').text=code
 return item
main=add(model,'LocalScript','STG-Velocity',build(True))
for name,code in sources.items():add(main,'ModuleScript',name,code)
ET.ElementTree(model).write(dist/'STG.rbxmx',encoding='utf-8')
assert len(ET.parse(dist/'STG.rbxmx').findall('Item/Item'))==len(sources)
