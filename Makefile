.PHONY: help # generate list of targets with descriptions                                                                
help:
	@echo "--------------------------------------------------------------------"
	@echo "glm_stackable_config: stackable toml config files" 
	@echo ""
	@echo "Typical usage:"
	@echo ""
	@echo "  make all"
	@echo ""
	@echo "--------------------------------------------------------------------"
	@echo ""
	@grep '^.PHONY: .* #' Makefile | sed 's/\.PHONY: \(.*\) # \(.*\)/\1:\t\t\2/' | expand -t20

.PHONY: all # clean format check test run
all: clean format check test run

.PHONY: clean # delete build and package artifacts
clean:
	gleam clean

.PHONY: format # gleam format
format:
	gleam format

.PHONY: check # gleam check
check:
	gleam check

.PHONY: run # gleam run
run:
	gleam run

.PHONY: test # gleam test
test:
	gleam test

