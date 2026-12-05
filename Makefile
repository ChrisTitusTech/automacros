.PHONY: check format format-check

LUA_SOURCES := automacros autolua_spell_audit.lua setfilters.lua tests/test_setfilters.lua

check: format-check
	luajit automacros/tests/test.lua
	luajit tests/test_setfilters.lua
	python3 -m unittest discover -s tests -p 'test_*.py'
	python3 -m unittest test_monk_melee

format:
	stylua --verify $(LUA_SOURCES)

format-check:
	stylua --check $(LUA_SOURCES)
