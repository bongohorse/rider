-- Which vehicle setup a run uses when nobody names one. Pure; the values live in main/game/presets.
-- `game` is the buggy the player drives: courses, own levels, official results. Gym cases (rider.gym_test) measure on
-- A, so their recorded expectations stay comparable while the player's buggy keeps being tuned.
local M={game='g',measurement='a'}
function M.default() return sys.get_config_string('rider.gym_test','')=='' and M.game or M.measurement end
return M
