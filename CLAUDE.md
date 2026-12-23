# Working on Onyx

- Work on `core-base`, one chunk at a time. Read HANDOFF.md first, then only the
  files you need.
- Short replies, quiet command output, no long logs in chat.
- Use the helpers without being asked. `scout` finds code, reads docs and long files,
  and runs the tests. `builder` writes routine code, pages and tests from a clear plan.
  Skip them for tiny jobs.
- Keep for yourself: the design, hard bugs, anything touching money, saving or
  permissions, and the final check of the helpers' work. Read their diff.
- Commit as BlckPhantom, author and committer. No AI names or credit lines in commits.
- No pull request unless asked.

After each chunk:

1. Run the tests, update HANDOFF.md (under 40 lines), push.
2. Remind the user to sync (pull) Onyx in Source Control.
3. Tell them to type `/clear`, and give one message to paste for the next chunk.
4. If the next chunk needs another model or effort for the main chat, say so then, so
   they can switch right after `/clear`.
