# Changing the kit

Every project that uses this kit runs its scripts, so a change here runs on other people's computers.

- Only the owner publishes, and only when the owner says so. Work on `main` reaches nobody until it has a `v` tag.
- Nothing about a person, an organization, a customer or a server goes in here, and no secret. The kit is public.
- `workflow.md` stays under 150 lines. A new line pushes an old one out.
- Plain `sh` and `git` only, so that it runs on macOS and Linux without installing anything.

To publish: `sh test/test.sh` must pass, the checks on GitHub must be green (Linux and macOS), then
`sh release.sh`, which makes the next number. Published versions are never moved or deleted.
