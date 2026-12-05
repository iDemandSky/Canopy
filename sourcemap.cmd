@echo off

rem Writes sourcemap.json for the Luau language server from the source project (src), not the Larvae build.
rojo sourcemap default.project.json -o sourcemap.json
