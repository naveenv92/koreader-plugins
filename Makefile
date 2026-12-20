.PHONY: test dotshelf

test:
	@set -e; for file in plugins/*.koplugin/*.lua tests/*.lua; do luac -p "$$file"; done
	@set -e; for test in tests/*.lua; do lua "$$test"; done

dotshelf: test
	@mkdir -p dist
	@set -e; stage=$$(mktemp -d); trap 'rm -rf "$$stage"' EXIT; \
	cp -R plugins/dotshelf.koplugin "$$stage/"; \
	cp docs/dotshelf.txt "$$stage/README.txt"; \
	(cd "$$stage" && zip -q -X release.zip dotshelf.koplugin/*.lua README.txt); \
	mv "$$stage/release.zip" dist/DotShelf-0.6-beta.zip
