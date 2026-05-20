--[[
    Description: Adjust selected pitch event values relative to center
    Version: 1.0.0
    Author: asknowledged
    Changelog:
        Initial Release
    About:
        Adjusts the values of the selected pitch events relative to the center value. That is:
        n -> 8192 + (n - 8192) * coefficient

]]--

local PITCH_CENTER = 8192
local PITCH_MAX = 16383
local MIDI_STATUS_PITCH_BEND_START = 0xE0
local MIDI_STATUS_PITCH_BEND_END = 0xEF

local editor = reaper.MIDIEditor_GetActive()
if not editor then return end

local take = reaper.MIDIEditor_GetTake(editor)
if not take then return end

-- Prompt the user for the adjustment coefficient (default 1.0)
local ok, user_input = reaper.GetUserInputs("Adjust pitch relative to center", 1, "Coefficient (e.g. 1.2):", "1.0")
if not ok then return end
local coefficient = tonumber(user_input)
if not coefficient then
    reaper.ShowMessageBox("Invalid coefficient entered, no adjustment made.","Warning", 0)
    return
end

reaper.Undo_BeginBlock()

-- Iterate selected MIDI events and adjust 14-bit pitch-bend events
local evtIdx = -1
while true do
    evtIdx = reaper.MIDI_EnumSelEvts(take, evtIdx)
    if evtIdx == -1 then break end

    local retval, sel, muted, ppqpos, msg = reaper.MIDI_GetEvt(take, evtIdx)
    if not retval or not msg or #msg < 3 then goto continue end

    local status = string.byte(msg, 1)
    -- pitch-bend messages: 0xE0..0xEF
    if status >= MIDI_STATUS_PITCH_BEND_START and status <= MIDI_STATUS_PITCH_BEND_END then
        local lsb = string.byte(msg, 2) or 0
        local msb = string.byte(msg, 3) or 0
        local oldVal = lsb + msb * 128
        local newVal = math.max(0, math.min(PITCH_MAX,
            math.floor((oldVal - PITCH_CENTER) * coefficient + PITCH_CENTER + 0.5)
        ))

        -- reaper.ShowConsoleMsg(string.format("oldVal=%d  newVal=%d\n", oldVal, newVal))

        local newLSB = newVal % 128
        local newMSB = math.floor(newVal / 128) % 128
        local newMsg = string.char(status, newLSB, newMSB)
        if #msg > 3 then newMsg = newMsg .. string.sub(msg, 4) end

        reaper.MIDI_SetEvt(take, evtIdx, sel, muted, ppqpos, newMsg)
    end

    ::continue::
end

reaper.MIDI_Sort(take)

-- Hack to make Reaper recognize that the item was altered
local item = reaper.GetMediaItemTake_Item(take)
reaper.SetMediaItemSelected(item, false)
reaper.SetMediaItemSelected(item, true)

reaper.Undo_EndBlock("Adjust selected pitch event values", 4)
