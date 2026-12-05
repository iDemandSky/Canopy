@echo off
rem Type-checks src and the type fixtures with luau-lsp. See tests/types/typecheck.mjs.
cd /d "%~dp0"
node tests/types/typecheck.mjs %*
