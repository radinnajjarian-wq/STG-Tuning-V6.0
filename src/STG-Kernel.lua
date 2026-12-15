-- STG-Kernel: one runtime per driver session. No global state.
return function(factories)
 local api={phase='boot',version='6.1'}
 local loaded,stack={},{}
 function api.defer(fn)
  assert(api.phase~='stopped','closed session')
  table.insert(stack,fn)
 end
 function api.stop()
  if api.phase=='stopped' then return end
  api.phase='stopped'
  for i=#stack,1,-1 do
   local ok,err=pcall(stack[i]); if not ok then warn('STG cleanup:',err) end
  end
  table.clear(stack)
 end
 function api.listen(signal,callback)
  assert(api.phase~='stopped','closed session')
  local c=signal:Connect(function(...)
   if api.phase=='ready' then return callback(...) end
  end)
  api.defer(function() c:Disconnect() end)
 end
 function api.install(id,...)
  assert(api.phase=='boot','registry sealed')
  assert(not loaded[id],'duplicate module: '..id)
  local factory=assert(factories[id],'unknown module: '..id)
  loaded[id]=true
  return factory(...)
 end
 function api.start(init)
  assert(api.phase=='boot','already started')
  local ok,err=pcall(function()
   init()
   for id in pairs(factories) do assert(loaded[id],'uninitialized module: '..id) end
  end)
  if not ok then api.stop();error('STG boot: '..tostring(err),0) end
  api.phase='ready'
 end
 return api
end
