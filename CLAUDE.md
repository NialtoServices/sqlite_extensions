# CLAUDE.md

- The gem packages every SQLite extension that is production-ready and not superseded. Test, debugging and diagnostic
  code stays out, however easy it would be to build; the README's "What is not included" section lists each exclusion
  and why.
- Adding, removing or re-pinning an extension changes `extensions.yml`, then the README's extension table and exclusion
  list, then `vendor/` through `rake vendor`. Never edit files under `vendor/` by hand; `rake vendor:verify` rejects
  them.
- `docs/maintenance.md` is the procedure for moving the SQLite, trunk and zlib pins forward. Read it before changing a
  pin, including when working an issue labelled `upstream`.
