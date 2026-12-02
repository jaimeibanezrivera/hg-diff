#!/usr/bin/env bash
# Builds a small, reproducible Mercurial repository for testing hg-diff.
#
# It has four authors, a named branch and a merge, a rename, public, draft and secret
# commits, nested directories, and a working copy with every kind of change: modified,
# added, removed, missing and untracked files.
#
# Usage: scripts/make-test-repo.sh <directory that does not hold a repository yet>
#
# Topics need the evolve extension. Set HG_DIFF_TOPIC_EXTENSION to the path of its `topic`
# extension (for example ~/.local/share/hg-evolve/hgext3rd/topic) to add two topic commits.
set -euo pipefail

dir=${1:?usage: make-test-repo.sh <directory>}
if [ -e "$dir/.hg" ]; then
    echo "$dir already holds a repository" >&2
    exit 1
fi
mkdir -p "$dir"
cd "$dir"

# Ignore the user's own configuration so the result is the same everywhere.
export HGPLAIN=1 HGRCPATH=
topic_ext=${HG_DIFF_TOPIC_EXTENSION:-}

hg init -q

alice="Alice Martin <alice@example.com>"
bob="Bob Stone <bob@example.com>"
carla="Carla Diaz <carla@example.com>"
dmitri="Dmitri Volkov <dmitri@example.com>"

n=0
commit() { # commit <author> <message>
    n=$((n + 1))
    hg commit -A -q -u "$1" -d "2024-01-$(printf %02d "$n") 12:00 +0000" -m "$2"
}

# 0
mkdir -p src/lib docs
echo "# test repo" > README.md
echo "print('main')" > src/main.lua
echo "def util(): pass" > src/lib/util.py
echo "guide" > docs/index.md
echo "notes" > "docs/my notes.md"
printf 'all:\n\ttrue\n' > Makefile
commit "$alice" "initial commit"

# 1
echo "print('more')" >> src/main.lua
mkdir -p src/components/ui
echo "button" > src/components/ui/button.js
echo "card" > src/components/ui/card.css
commit "$bob" "add ui components"

# 2: a rename
mkdir -p docs/guide
hg mv -q docs/index.md docs/guide/index.md
commit "$alice" "move the guide"

# 3: a commit on the named branch
hg branch -q stable
echo "def util(): return 1" > src/lib/util.py
commit "$bob" "stable: fix util"

# 4: back on default
hg update -q default
echo "more docs" >> README.md
commit "$carla" "update the readme"

# 5: merge the branch into default (a merge commit)
hg merge -q stable
commit "$dmitri" "merge stable into default"

# 6
echo "fn extra() {}" > src/lib/extra.rs
commit "$dmitri" "add extra"

# Topics, when the extension is available: rev 7 and 8.
if [ -n "$topic_ext" ]; then
    hg --config "extensions.topic=$topic_ext" topic -q search
    echo "search" > src/search.lua
    n=$((n + 1))
    hg --config "extensions.topic=$topic_ext" commit -A -q -u "$carla" \
        -d "2024-01-$(printf %02d "$n") 12:00 +0000" -m "feat: search"
    echo "search 2" >> src/search.lua
    n=$((n + 1))
    hg --config "extensions.topic=$topic_ext" commit -q -u "$carla" \
        -d "2024-01-$(printf %02d "$n") 12:00 +0000" -m "feat: search results"
fi

# Phases: everything up to rev 4 is public, the last commit is secret, the rest is draft.
hg phase -q --public -r 4
hg phase -q --secret --force -r tip

# The working copy: M, A, R, ! and ? files (and a path with a space).
echo "print('changed')" >> src/main.lua           # M
echo "changed" >> "docs/my notes.md"              # M
echo "print('added')" > src/lib/added.lua         # A
hg add -q src/lib/added.lua
hg rm -q docs/guide/index.md                      # R
rm Makefile                                       # !
echo "untracked" > notes.txt                      # ?
mkdir -p scratch/tmp
echo "{}" > scratch/tmp/a.json                    # ?
