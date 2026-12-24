# With XEL: scripts written once

For servers that run Onyx next to the real XEL. A later chunk (after Qbox). **Not built yet.** The
pictures are mockups. XEL scripts without XEL: docs/xel-scripts.md.

![The admin menu with XEL](xel-admin.jpg)
![One script on two servers](xel-script.jpg)

## What it's for
A script written with Onyx's functions works on Onyx alone and on Onyx with XEL, with nothing changed
in it. Until now scripts can only read XEL's money, jobs and gangs. Onyx has to be there: this doesn't
make Onyx scripts run on a server with only XEL.

## How it works
- **A small resource, `onyx_xel`**, holds an unedited copy of XEL's own SDK and passes changes on to
  XEL. Only Onyx's core may call it. A server without XEL can leave it out.
- **Scripts still get their answer at once.** From 1.1 on, XEL answers on the spot for a player who is
  playing. At the start `onyx_xel` checks that with a harmless read. If it doesn't (an older XEL, or
  no `onyx_xel`), scripts can only read, as now, and the console says why.
- **A late answer** gives the script a reason and goes in the log. Onyx never tries a change twice.
- **Same reasons**: XEL's `not_enough_money` comes back as Onyx's `not_enough`, and so on.
- **Permissions**: a script still needs `onyx allow`, as it does without XEL.

## Who keeps what
| | Onyx alone | With XEL |
|---|---|---|
| Money, jobs, gangs | Onyx | XEL: its accounts, jobs, gangs and grades |
| Items | Phantom Inventory | XEL's, through Phantom Inventory |
| Characters and their screen | Onyx | XEL |
| Pay | Onyx | XEL |
| The game's stores | Onyx | off, as now |
| Script data | Onyx, for each character | Onyx, for each XEL character |
| Owned cars | Onyx | Onyx, or XEL if its garages run |

- **More accounts in one change, buying and selling**: all of it happens or none of it.
- **Events**: when XEL changes money, a job or a gang, Onyx's own event goes out, once.
- **Script data** saved for a player before this goes to the first XEL character they play, once.
- **Onyx's own saved money, jobs and gangs** aren't touched. They are there again without XEL.

## Owned cars
- Onyx's cars and garages work for XEL characters, paid with XEL's money.
- If `xel_garage` runs, Onyx's owned cars stay off, so there are never two garage systems. `/mycars`
  says "XEL's garages keep the cars on this server."
- A setting in `onyx_cars` forces it on or off.

## Staff
The admin menu gives and takes XEL's money, jobs and gangs. A small XEL tag shows whose they are.

## Other ways, and why not
- **Calling XEL's core directly**: no extra resource, but XEL says those calls can change any time.
- **An adapter in every script**: nothing in the core, but then scripts aren't written once.

## To test
- With the stand-in XEL: every change, every reason, a late answer, an old XEL, no `onyx_xel`.
- With the real XEL 1.1.2. So far its code has only been read, not run with Onyx.
