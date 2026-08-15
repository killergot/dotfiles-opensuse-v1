function fish_user_key_bindings
    bind -M default space,? rub_fish_help
    bind -M default space,comma rub_fish_help
    bind -M default space,ю rub_fish_help

    bind -M default space,L rub_terminal_tools_help
    bind -M default space,Д rub_terminal_tools_help
    bind -M default space,д rub_terminal_tools_help

    # Russian keyboard layout aliases for common vi normal-mode actions.
    bind -M default р 'fish_vi_run_count backward-char'
    bind -M default о 'fish_vi_run_count down-or-search'
    bind -M default л 'fish_vi_run_count up-or-search'
    bind -M default д 'fish_vi_run_count forward-char'

    bind -M default и 'fish_vi_run_count backward-word'
    bind -M default И 'fish_vi_run_count backward-bigword'
    bind -M default ц 'fish_vi_run_count forward-word-vi'
    bind -M default Ц 'fish_vi_run_count forward-bigword-vi'
    bind -M default у 'fish_vi_run_count forward-word-end'
    bind -M default У 'fish_vi_run_count forward-bigword-end'

    bind -M default -m insert ш repaint-mode
    bind -M default -m insert Ш beginning-of-line repaint-mode
    bind -M default -m insert ф 'set fish_cursor_end_mode exclusive' forward-single-char repaint-mode
    bind -M default -m insert Ф 'set fish_cursor_end_mode exclusive' end-of-line repaint-mode
    bind -M default -m insert щ 'set fish_cursor_end_mode exclusive' insert-line-under repaint-mode
    bind -M default -m insert Щ 'set fish_cursor_end_mode exclusive' insert-line-over repaint-mode

    bind -M default г undo
    bind -M default ч __fish_vi_delete_char
    bind -M default Ч __fish_vi_backward_delete_char
    bind -M default в 'fish_vi_start_operator delete'
    bind -M default с 'fish_vi_start_operator change'
    bind -M default н 'fish_vi_start_operator yank'
    bind -M default Н kill-whole-line yank
    bind -M default В kill-line
    bind -M default С kill-line repaint-mode

    bind -M default з 'set -g fish_cursor_end_mode exclusive' forward-char 'set -g fish_cursor_end_mode inclusive' yank
    bind -M default З yank
    bind -M default м begin-selection repaint-mode

    bind -M default а forward-jump
    bind -M default А backward-jump
    bind -M default е forward-jump-till
    bind -M default Е backward-jump-till
    bind -M default ж repeat-jump
    bind -M default б repeat-jump-reverse

    bind -M default к repaint-mode
    bind -M default К repaint-mode

    bind -M default п,п beginning-of-buffer
    bind -M default П end-of-buffer
    bind -M default п,у 'fish_vi_run_count backward-word-end'
    bind -M default п,У 'fish_vi_run_count backward-bigword-end'
    bind -M default -m insert ю history-pager repaint-mode

    bind -M operator р 'fish_vi_exec_motion backward-char'
    bind -M operator о 'fish_vi_exec_motion down-line'
    bind -M operator л 'fish_vi_exec_motion up-line'
    bind -M operator д 'fish_vi_exec_motion forward-char'
    bind -M operator и 'fish_vi_exec_motion backward-word'
    bind -M operator И 'fish_vi_exec_motion backward-bigword'
    bind -M operator ц 'fish_vi_exec_motion forward-word-vi'
    bind -M operator Ц 'fish_vi_exec_motion forward-bigword-vi'
    bind -M operator у 'fish_vi_exec_motion forward-word-end'
    bind -M operator У 'fish_vi_exec_motion forward-bigword-end'
    bind -M operator в 'fish_vi_exec_motion --linewise'
    bind -M operator с 'fish_vi_exec_motion --linewise'
    bind -M operator н 'fish_vi_exec_motion --linewise'
end
