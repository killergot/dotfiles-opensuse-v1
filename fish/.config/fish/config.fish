if status is-interactive
    set -l user_key_bindings ~/.config/fish/functions/fish_user_key_bindings.fish
    test -r $user_key_bindings; and source $user_key_bindings

    set -g fish_key_bindings fish_vi_key_bindings
    functions -q fish_user_key_bindings; and fish_user_key_bindings
    set -g fish_bind_mode insert

    if test -x ~/.local/bin/rubctl
        ~/.local/bin/rubctl terminal-image show
    else if command -q rubctl
        rubctl terminal-image show
    end
end

# Qwen Code PATH block begin
set -gx PATH '/home/rub/.local/bin' $PATH
# Qwen Code PATH block end

set -gx EDITOR nvim
set -gx VISUAL nvim

function lazyvim
    env NVIM_APPNAME=nvim-lazyvim nvim $argv
end

function calc
    flatpak run io.github.Qalculate $argv
end

function calculate
    calc $argv
end

function cal
    if test (count $argv) -eq 0
        command cal -3
    else
        command cal $argv
    end
end
