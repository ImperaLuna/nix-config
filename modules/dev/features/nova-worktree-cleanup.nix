{ ... }:

{
  # Removes Nova worktrees (~/Projects/Nova-Desktop/Nova/.worktrees and Claude Code's
  # .claude/worktrees) whose pull request is merged or closed. Claude
  # threads add them to test on this machine and often end before their PR
  # does, so nobody removes them by hand (about 1 GB each). A worktree with
  # no PR (a local experiment) or an open one stays, and so does one a
  # process is working in. Uncommitted changes are saved as a patch first.
  # It also empties Nova's git-ignored scratch dir (~/Projects/Nova-Desktop/Nova/.scratch)
  # of entries untouched for a week, and removes stray ~/Projects/nova-*
  # folders, which Nova's AGENTS.md forbids, after the same week.
  # And it fast-forwards ~/Projects/Nova-Desktop/Nova to GitHub's main, so local Claude
  # sessions read the current AGENTS.md (IMP-220); when it can't (another
  # branch checked out, uncommitted changes, local commits), it warns in the
  # journal and with a notification instead.
  flake.modules.homeManager.dev-feature-nova-worktree-cleanup = { pkgs, ... }:
    let
      cleanup = pkgs.writeShellApplication {
        name = "nova-worktree-cleanup";
        runtimeInputs = with pkgs; [ coreutils findutils gawk gh git gnugrep libnotify ];
        text = ''
          repo="$HOME/Projects/Nova-Desktop/Nova"
          github_repo="ImperaLuna/Nova"
          patches="''${XDG_STATE_HOME:-$HOME/.local/state}/nova-worktree-cleanup"
          if [ ! -e "$repo/.git" ]; then
            echo "<4>No Nova checkout at $repo, so nothing was cleaned or updated."
            exit 0
          fi
          mkdir -p "$patches"

          # A journal warning (systemd reads the <4> prefix) and a notification.
          warn() {
            echo "<4>$1"
            notify-send --app-name "Nova checkout" "Nova checkout isn't on main" "$1" || true
          }

          # Over HTTPS with gh's login: this machine's SSH setup needs
          # `-F /dev/null` and an agent a timer may not have.
          if ! git -C "$repo" -c credential.helper= -c credential.helper='!gh auth git-credential' \
            fetch --quiet "https://github.com/$github_repo.git" main:refs/remotes/origin/main; then
            warn "Can't fetch main from GitHub; $repo stays where it is."
          elif branch=$(git -C "$repo" branch --show-current) && [ "$branch" != main ]; then
            warn "$repo has ''${branch:-a detached HEAD} checked out, not main, so it isn't kept current. Check out main there."
          elif [ -n "$(git -C "$repo" status --porcelain --untracked-files=no)" ]; then
            warn "$repo has uncommitted changes, so it can't fast-forward to main. Commit, stash or drop them."
          elif ! git -C "$repo" merge --quiet --ff-only origin/main; then
            warn "$repo's main can't fast-forward to GitHub's main (local commits?)."
          else
            echo "$repo is at main $(git -C "$repo" rev-parse --short HEAD)"
          fi

          in_use() {
            local cwd
            for link in /proc/[0-9]*/cwd; do
              cwd=$(readlink "$link" 2>/dev/null) || continue
              case "$cwd/" in "$1"/*) return 0 ;; esac
            done
            return 1
          }

          git -C "$repo" worktree list --porcelain | awk '/^worktree /{ print substr($0, 10) }' |
            while read -r worktree; do
              case "$worktree" in
                "$repo/.worktrees/"* | "$repo/.claude/worktrees/"*) ;;
                *) continue ;;
              esac
              commit=$(git -C "$worktree" rev-parse HEAD) || continue
              if ! states=$(gh api "repos/$github_repo/commits/$commit/pulls" --jq '.[].state'); then
                echo "skip $worktree: can't ask GitHub about $commit"
                continue
              fi
              if [ -z "$states" ]; then
                echo "keep $worktree: no pull request"
                continue
              fi
              if printf '%s\n' "$states" | grep -qx open; then
                echo "keep $worktree: pull request still open"
                continue
              fi
              if in_use "$worktree"; then
                echo "keep $worktree: a process is working in it"
                continue
              fi
              patch="$patches/$(basename "$worktree")-$(date +%F).patch"
              git -C "$worktree" diff HEAD > "$patch"
              saved=""
              if [ -s "$patch" ]; then saved=" (changes in $patch)"; else rm "$patch"; fi
              git -C "$repo" worktree remove --force "$worktree"
              echo "removed $worktree$saved"
            done

          git -C "$repo" worktree prune
          find "$patches" -name '*.patch' -mtime +30 -delete

          # Scratch that nobody touched for a week: the thread that made it is done.
          stale_days=7
          for dir in "$repo/.scratch"/* "$HOME/Projects"/nova-*; do
            [ -d "$dir" ] || continue
            [ -z "$(find "$dir" -newermt "$stale_days days ago" -print -quit)" ] || continue
            if in_use "$dir"; then
              echo "keep $dir: a process is working in it"
              continue
            fi
            rm -rf "$dir"
            echo "removed $dir"
          done
        '';
      };
    in
    {
      home.packages = [ cleanup ];

      systemd.user.services.nova-worktree-cleanup = {
        Unit.Description = "Remove finished Nova worktrees and stale Nova scratch, fast-forward the Nova checkout";
        Service = {
          Type = "oneshot";
          ExecStart = "${cleanup}/bin/nova-worktree-cleanup";
        };
      };

      systemd.user.timers.nova-worktree-cleanup = {
        # Hourly, so a merge reaches the checkout about as soon as it reaches
        # the installed Nova (nova-auto-update).
        Unit.Description = "Remove finished Nova worktrees and update the Nova checkout hourly";
        Timer = {
          OnCalendar = "hourly";
          Persistent = true;
        };
        Install.WantedBy = [ "timers.target" ];
      };
    };
}
