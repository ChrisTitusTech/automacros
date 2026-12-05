.PHONY: check

check:
	luajit automacros/tests/test.lua
	luajit tests/test_setfilters.lua
	python3 -m unittest discover -s tests -p 'test_*.py'
	python3 -m unittest test_monk_melee
