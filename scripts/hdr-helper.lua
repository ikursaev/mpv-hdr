local options = require 'mp.options'
local utils = require 'mp.utils'

-- Resolve path to HDRCmd.exe sitting next to this script
local script_dir = mp.get_script_directory()
    or utils.split_path(mp.get_property("script-file") or "")
local mpv_config_dir = mp.find_config_file("scripts") or ""
local default_hdrcmd = utils.join_path(mpv_config_dir, "hdr-helper/HDRCmd.exe")

local opts = {
    hdrcmd_path = default_hdrcmd,
    show_notification = true,
    notification_duration = 4,
    notification_text = "HDR content detected — click HDR button to enable Windows HDR",
    auto_enable_on_hdr = false,
    auto_disable_on_close = true,
}
options.read_options(opts, "hdr-helper")

local is_hdr_content = false
local hdr_currently_on = false
local prompted_for_this_file = false

local function run_hdrcmd(arg, callback)
    mp.command_native_async({
        name = "subprocess",
        args = { opts.hdrcmd_path, arg },
        playback_only = false,
        capture_stdout = true,
    }, callback or function() end)
end

-- Query Windows HDR state via HDRCmd exit code: 0=on, 1=off, 2=unsupported
local function refresh_hdr_state(then_update)
    mp.command_native_async({
        name = "subprocess",
        args = { opts.hdrcmd_path, "status", "--mode=exitcode" },
        playback_only = false,
        capture_stdout = true,
    }, function(_, result)
        if result and result.status == 0 then
            hdr_currently_on = true
        elseif result and result.status == 1 then
            hdr_currently_on = false
        end
        if then_update then then_update() end
    end)
end

local function update_uosc_button()
    if not is_hdr_content then
        mp.commandv("script-message-to", "uosc", "set-button", "hdr_indicator", "")
        return
    end
    local props = utils.format_json({
        icon = "desktop_windows",
        active = hdr_currently_on,
	badge = "HDR",
        tooltip = hdr_currently_on
            and "Windows HDR ✓"
            or "Windows HDR ✗",
        command = "script-message toggle-hdr",
    })
    mp.commandv("script-message-to", "uosc", "set-button", "hdr_indicator", props)
end

mp.register_script_message("toggle-hdr", function()
    local target = hdr_currently_on and "off" or "on"
    run_hdrcmd(target, function()
        mp.add_timeout(0.5, function()
            refresh_hdr_state(function()
                update_uosc_button()
                mp.osd_message("Windows HDR: " .. (hdr_currently_on and "on" or "off"), 2)
            end)
        end)
    end)
end)

mp.observe_property("video-params/primaries", "string", function(_, primaries)
    is_hdr_content = (primaries == "bt.2020")
    if is_hdr_content and not prompted_for_this_file then
        prompted_for_this_file = true
        refresh_hdr_state(function()
            if not hdr_currently_on then
                if opts.auto_enable_on_hdr then
                    -- Auto-enable: skip notification, just toggle
                    mp.command_native_async({
                        name = "subprocess",
                        args = { opts.hdrcmd_path, "on" },
                        playback_only = false,
                        capture_stdout = true,
                    }, function()
                        mp.add_timeout(0.5, function()
                            refresh_hdr_state(update_uosc_button)
                        end)
                    end)
                elseif opts.show_notification then
                    -- Manual mode: show notification prompting user to click
                    mp.osd_message(opts.notification_text, opts.notification_duration)
                end
            end
            update_uosc_button()
        end)
    else
        update_uosc_button()
    end
end)

mp.register_event("file-loaded", function()
    prompted_for_this_file = false
    refresh_hdr_state(update_uosc_button)
end)

mp.register_event("end-file", function()
    is_hdr_content = false
    update_uosc_button()
end)

mp.register_event("shutdown", function()
    if opts.auto_disable_on_close and hdr_currently_on then
        mp.command_native({
            name = "subprocess",
            args = { opts.hdrcmd_path, "off" },
            playback_only = false,
            capture_stdout = true,
        })
    end
end)