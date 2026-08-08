if status is-interactive
# Commands to run in interactive sessions can go here
end

# Qwen Code PATH block begin
set -gx PATH '/home/rub/.local/bin' $PATH
# Qwen Code PATH block end

set -gx EDITOR nvim
set -gx VISUAL nvim

function lazyvim
    env NVIM_APPNAME=nvim-lazyvim nvim $argv
end
