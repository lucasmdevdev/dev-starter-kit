# Git Advanced Cheatsheet (2026)

> Beyond the basics. Rebase, bisect, worktrees, reflog, stash, hooks, and recovery techniques.

---

## Interactive Rebase

```bash
# Rebase last N commits interactively
git rebase -i HEAD~5

# Rebase onto another branch
git rebase -i main

# Rebase commands (in the editor):
#   pick   = keep commit as-is
#   reword = keep commit, edit message
#   edit   = pause to amend the commit
#   squash = meld into previous commit (keep both messages)
#   fixup  = meld into previous commit (discard this message)
#   drop   = delete commit entirely

# Abort a rebase in progress
git rebase --abort

# Continue after resolving conflicts
git rebase --continue

# Skip current commit during rebase
git rebase --skip

# Autosquash: auto-arrange fixup commits
git commit --fixup=abc1234              # Create fixup commit
git rebase -i --autosquash main        # Auto-reorder fixups

# Rebase preserving merge commits
git rebase -i --rebase-merges main
```

---

## Reflog — Your Safety Net

```bash
# Show reflog (every HEAD movement)
git reflog                             # Short format
git reflog show --date=relative        # With relative dates
git reflog show --all                  # All refs, not just HEAD

# Recover deleted branch
git reflog                             # Find the commit hash
git checkout -b recovered-branch abc1234

# Undo a bad rebase
git reflog                             # Find pre-rebase HEAD
git reset --hard HEAD@{5}             # Reset to that point

# Recover dropped commits
git reflog                             # Find the commit
git cherry-pick abc1234                # Apply it to current branch

# Reflog expires after 90 days (30 for unreachable commits)
# Force garbage collection (don't do this if you need to recover!)
git gc --prune=now
```

---

## Stash — Advanced Usage

```bash
# Basic stash
git stash                              # Stash tracked changes
git stash -u                           # Include untracked files
git stash -a                           # Include ignored files too
git stash push -m "work in progress"   # With descriptive message

# Stash specific files
git stash push -m "just styles" -- src/styles/

# List stashes
git stash list                         # Show all stashes
git stash show                         # Show latest stash diff summary
git stash show -p                      # Show latest stash full diff
git stash show stash@{2} -p           # Show specific stash diff

# Apply stashes
git stash pop                          # Apply latest + remove from list
git stash apply                        # Apply latest, keep in list
git stash apply stash@{2}             # Apply specific stash
git stash pop --index                  # Restore staged/unstaged state

# Drop stashes
git stash drop                         # Drop latest
git stash drop stash@{2}              # Drop specific
git stash clear                        # Drop ALL stashes (careful!)

# Create branch from stash
git stash branch feature-x stash@{0}  # New branch + apply stash
```

---

## Bisect — Find the Bug

```bash
# Start bisecting
git bisect start

# Mark current commit as bad
git bisect bad

# Mark a known good commit
git bisect good v1.0.0                 # Tag, branch, or hash

# Git checks out middle commit — test it, then:
git bisect good                        # If this commit is fine
git bisect bad                         # If this commit has the bug

# Repeat until Git finds the first bad commit

# Reset when done
git bisect reset

# Automated bisect with a test script
git bisect start HEAD v1.0.0
git bisect run npm test                # Runs test on each commit
# Exit code 0 = good, non-zero = bad

# Automated with custom script
git bisect run ./test-for-bug.sh

# Skip a commit (can't test it)
git bisect skip

# View bisect log
git bisect log
```

---

## Worktrees — Multiple Branches at Once

```bash
# Create a new worktree for a branch
git worktree add ../hotfix-branch hotfix/critical
# Now you have two directories, each on a different branch

# Create worktree with new branch
git worktree add -b feature/new ../feature-new main

# List all worktrees
git worktree list

# Remove a worktree
git worktree remove ../hotfix-branch

# Prune stale worktree entries
git worktree prune

# Use case: Review PR while keeping your work intact
git worktree add ../pr-review pr-branch
cd ../pr-review
# Review, test, then remove
cd ../main-repo
git worktree remove ../pr-review
```

---

## Cherry-Pick

```bash
# Apply specific commit to current branch
git cherry-pick abc1234

# Cherry-pick without committing (stage only)
git cherry-pick --no-commit abc1234

# Cherry-pick range of commits
git cherry-pick abc1234..def5678       # Exclusive of first
git cherry-pick abc1234^..def5678      # Inclusive

# Cherry-pick from another remote
git fetch upstream
git cherry-pick upstream/main~3        # 3rd commit from upstream/main

# Resolve conflicts during cherry-pick
git cherry-pick --continue             # After resolving
git cherry-pick --abort                # Cancel
git cherry-pick --skip                 # Skip this commit
```

---

## Log — Advanced Querying

```bash
# Graph view
git log --oneline --graph --decorate --all

# Search commit messages
git log --grep="fix login"             # Message contains "fix login"
git log --grep="fix" --grep="auth" --all-match  # Both terms

# Search code changes
git log -S "functionName"              # Commits that add/remove this string
git log -G "regex_pattern"             # Commits matching regex in diff
git log -p -S "TODO"                   # Show full diff for matches

# Filter by file
git log -- src/auth/                   # Commits touching this path
git log --follow -- src/utils.ts       # Follow file renames

# Filter by author / date
git log --author="John"               # Filter by author
git log --since="2024-01-01" --until="2024-06-01"
git log --after="3 weeks ago"

# Format output
git log --format="%h %an %s" -20      # Hash, author, subject
git log --format="%h %ad %s" --date=short  # With short date

# Show files changed per commit
git log --stat                         # File change summary
git log --name-only                    # Just filenames
git log --diff-filter=D -- .           # Only deleted files

# Shortlog (summary by author)
git shortlog -sn --all                 # Commit count by author
git shortlog -sn --since="1 month ago"
```

---

## Reset, Restore & Revert

```bash
# --- Reset (move branch pointer) ---
git reset --soft HEAD~1                # Undo commit, keep changes staged
git reset --mixed HEAD~1               # Undo commit, keep changes unstaged (default)
git reset --hard HEAD~1                # Undo commit, DISCARD changes (dangerous)
git reset --hard origin/main           # Match remote exactly (dangerous)

# --- Restore (undo file changes, safe) ---
git restore file.txt                   # Discard unstaged changes to file
git restore --staged file.txt          # Unstage file (keep changes)
git restore --source=HEAD~3 file.txt   # Restore file from 3 commits ago
git restore --staged --worktree file.txt  # Unstage AND discard changes

# --- Revert (create undo commit, safe for shared branches) ---
git revert abc1234                     # Create commit that undoes abc1234
git revert --no-commit abc1234         # Stage the undo without committing
git revert -m 1 abc1234               # Revert a merge commit (keep parent 1)
git revert HEAD~3..HEAD                # Revert last 3 commits
```

---

## Diff — Advanced

```bash
# Staged changes (what will be committed)
git diff --staged                      # or --cached

# Compare branches
git diff main..feature                 # Difference between tips
git diff main...feature                # Changes since branches diverged

# Word-level diff (better for prose)
git diff --word-diff

# Stat only (summary)
git diff --stat main..feature

# Show only filenames
git diff --name-only main..feature
git diff --name-status main..feature   # With status (A/M/D)

# Diff specific file between branches
git diff main..feature -- src/app.ts

# Ignore whitespace
git diff -w                            # Ignore all whitespace
git diff --ignore-blank-lines
```

---

## Tags

```bash
# Create tags
git tag v1.0.0                         # Lightweight tag
git tag -a v1.0.0 -m "Release 1.0.0"  # Annotated tag (recommended)
git tag -a v1.0.0 abc1234              # Tag specific commit

# List tags
git tag                                # All tags
git tag -l "v1.*"                      # Filter with glob
git tag -l --sort=-v:refname           # Sort by version (newest first)

# Push tags
git push origin v1.0.0                 # Push specific tag
git push origin --tags                 # Push all tags

# Delete tags
git tag -d v1.0.0                      # Delete local
git push origin --delete v1.0.0        # Delete remote
```

---

## Hooks (`.git/hooks/`)

```bash
# Common hooks (create executable scripts in .git/hooks/):

# pre-commit — Run before commit (lint, format, tests)
#!/bin/sh
npm run lint-staged || exit 1

# commit-msg — Validate commit message format
#!/bin/sh
if ! grep -qE "^(feat|fix|docs|style|refactor|test|chore):" "$1"; then
  echo "Error: Commit message must start with type (feat:, fix:, etc.)"
  exit 1
fi

# pre-push — Run before push (full tests)
#!/bin/sh
npm test || exit 1

# Use Husky for easier hook management:
# npx husky init
# echo "npm run lint-staged" > .husky/pre-commit
```

---

## Recovery Recipes

```bash
# "I committed to the wrong branch"
git log --oneline -1                   # Note the commit hash
git reset --soft HEAD~1                # Undo commit, keep changes
git stash                              # Stash changes
git checkout correct-branch
git stash pop                          # Apply changes
git commit

# "I need to undo a push to main"
git revert abc1234                     # Safe: creates undo commit
git push                               # Push the revert

# "I accidentally deleted a branch"
git reflog                             # Find last commit of the branch
git checkout -b restored-branch abc1234

# "I need to split a commit into two"
git rebase -i HEAD~3                   # Mark commit as 'edit'
git reset HEAD~1                       # Unstage the commit's changes
git add file1.txt && git commit -m "First part"
git add file2.txt && git commit -m "Second part"
git rebase --continue

# "I want to undo everything and start fresh"
git fetch origin
git reset --hard origin/main           # Match remote exactly
git clean -fd                          # Remove untracked files/dirs

# "File was deleted commits ago, I need it back"
git log --all --full-history -- path/to/file  # Find when it was deleted
git checkout abc1234^ -- path/to/file          # Restore from parent of deleting commit
```

---

## Useful Config

```bash
# Better merge conflicts
git config --global merge.conflictstyle diff3

# Auto-rebase on pull
git config --global pull.rebase true

# Prune on fetch
git config --global fetch.prune true

# Auto-setup remote tracking
git config --global push.autoSetupRemote true

# Sign commits with SSH key
git config --global gpg.format ssh
git config --global user.signingkey ~/.ssh/id_ed25519.pub
git config --global commit.gpgsign true

# Delta pager (better diffs) — install: cargo install git-delta
git config --global core.pager delta
git config --global delta.navigate true
git config --global delta.side-by-side true
```

---

*Developer Starter Kit 2026 -- LucasDev*
