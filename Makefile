.PHONY: test format repo

# Run the tests (needs nvim 0.10+ and hg). `make test SPEC=graph` runs only matching specs.
test:
	nvim --headless -u NONE -l tests/run.lua $(SPEC)

# Format the code with stylua (https://github.com/JohnnyMorganz/StyLua), as CI checks it.
format:
	stylua lua plugin tests

# Build the test repository to try hgdiff by hand: make repo DIR=/tmp/hgdiff-test
repo:
	@test -n "$(DIR)" || (echo "usage: make repo DIR=<new directory>" >&2; exit 1)
	scripts/make-test-repo.sh $(DIR)
