-- Replace all placeholders with your reviewed PUBLIC repository and exact commit.
local url='https://raw.githubusercontent.com/OWNER/REPO/COMMIT_SHA/dist/STG.client.lua'
assert(not url:find('COMMIT_SHA',1,true),'Use the pinned loader from the GitHub Actions run summary')
local source=game:HttpGet(url)
assert(source:find('STG Tuning Extras V6.1',1,true),'Unexpected STG response')
local start,err=loadstring(source,'STG_Velocity')
assert(start,err)
return start()
