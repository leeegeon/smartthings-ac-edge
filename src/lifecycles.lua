-- libraries
local log = require('log')
local capabilities = require('st.capabilities')

-- files
local config = require('config')
local disco = require('disco')
local broadlink = require('broadlink')

local lifecycle_handler = {}

function lifecycle_handler.init(driver, device)
  log.info('lifecycle_handler.init() entered for device with device_network_id='..device.device_network_id)

  if device.device_network_id:find("^BroadlinkRM_Virtual") or device.device_network_id:find("^BroadlinkRM_AC") then
    -- this is a virtual remote or AC device, no Broadlink LAN init needed
    log.info('lifecycle_handler.init() exiting')
    return
  end


  -- this must be a BroadlinkRM LAN device

  -- find the device's current IP
  local pref_ip = broadlink.get_preferred_ip(device)
  if not driver._macaddr_to_ip[device.device_network_id] or not driver._macaddr_to_device_type[device.device_network_id] then
    -- no cached info, broadcast to discover
    disco.do_discover(driver, nil, pref_ip or config.DEFAULT_BROADLINK_IP)
  end

  local device_ip = broadlink.sync_device_ip(driver, device)
  log.info('using ip='..tostring(device_ip)..' for device with macaddr='..device.device_network_id)
  local device_type = driver._macaddr_to_device_type[device.device_network_id] or device:get_field("broadlink_device_type") or 0x5f36
  device:set_field("broadlink_device_type", device_type, { persist = true })

  broadlink.auth(device)

  -------------------
  -- Set up scheduled
  -- services once the
  -- driver gets
  -- initialized.

--   -- Ping schedule.
--   device.thread:call_on_schedule(
--     config.SCHEDULE_PERIOD,
--     function ()
--       return commands.ping(
--         driver.server.ip,
--         driver.server.port,
--         device)
--     end,
--     'Ping schedule')

--   -- Refresh schedule
--   device.thread:call_on_schedule(
--     config.SCHEDULE_PERIOD,
--     function ()
--       return commands.refresh(nil, device)
--     end,
--     'Refresh schedule')
  log.info('lifecycle_handler.init() exiting')
end

function lifecycle_handler.added(driver, device)
  log.info('lifecycle_handler.added() entered')
  device:emit_event(capabilities.switch.switch('off'))
  log.info('lifecycle_handler.added() exiting')
end

function lifecycle_handler.infoChanged(driver, device, event, args)
  log.info('lifecycle_handler.infoChanged() entered for device_network_id='..tostring(device.device_network_id))
  if device.device_network_id:find("^BroadlinkRM_Virtual") or device.device_network_id:find("^BroadlinkRM_AC") then
    return
  end

  local old_ip = args and args.old_st_store and args.old_st_store.preferences and args.old_st_store.preferences.ipAddress
  local new_ip = device.preferences and device.preferences.ipAddress
  local pref_ip = broadlink.get_preferred_ip(device)
  local is_cleared = (type(new_ip) ~= "string" or new_ip:match("^%s*$") ~= nil)

  if old_ip ~= new_ip and is_cleared then
    device:set_field("ip", nil, { persist = true })
    if driver._macaddr_to_ip then
      driver._macaddr_to_ip[device.device_network_id] = nil
    end
    disco.do_discover(driver, nil, false)
  end

  local resolved_ip, changed = broadlink.sync_device_ip(driver, device)
  if changed or (old_ip ~= new_ip and pref_ip) then
    log.info('infoChanged resolved Broadlink IP='..tostring(resolved_ip)..' changed='..tostring(changed))
    broadlink.auth(device)
  end
end

function lifecycle_handler.removed(_, device)
  log.info('lifecycle_handler.removed() entered')
  -- Notify device that the device
  -- instance has been deleted and
  -- parent node must be deleted at
  -- device app.
--   commands.send_lan_command(
--     device.device_network_id,
--     'POST',
--     'delete')

  -- Remove Schedules created under
  -- device.thread to avoid unnecessary
  -- CPU processing.
  for timer in pairs(device.thread.timers) do
    device.thread:cancel_timer(timer)
  end

  log.info('lifecycle_handler.removed() exiting')
end

return lifecycle_handler