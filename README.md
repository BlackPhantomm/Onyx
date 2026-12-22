# Onyx

Created by BlckPhantom

![Onyx](docs/onyx-banner.jpg)

A framework for [FasterMP](https://github.com/traidy2222/FasterMP) servers: a
base that any server can run and any creator can build on.

**Status: design stage.** Nothing is built yet and there is no release date.

## The idea

Most servers need the same basics: who is staff, who the players are, what they
own, whether a door is locked, and what gets logged. Right now scripts often
handle all of that on their own, each with its own timers, updates and saved
data. Onyx will do it once and share the result with every script.

My own scripts will use it, but it isn't being made just for them.

## What it's meant to do

- **Better sync.** FasterMP already moves players and cars. Onyx will handle
  what scripts add on top, like money, jobs, doors, weather and vehicle data.
  The server holds one true version, and anyone who joins late or reconnects
  gets the current state right away.
- **Less stress.** Scripts react when something happens, so they don't have to
  keep checking for it. Updates go out only when something changes, and only to
  the players who need them.
- **See what's heavy.** Owners will be able to see which connected scripts are
  doing the most work.
- **Built for creators.** Clear docs, an example script to start from, a stable
  set of functions, ready-made staff checks and an in-game settings panel.

## With XEL

Onyx will run on its own or alongside
[XEL](https://github.com/xel-framework/xel). If XEL is on the server, XEL keeps
the money and items, so nothing gets counted twice. The plan is that a script
written once works on both.

Onyx isn't here to push XEL out. It's a lighter base for any kind of server, and
I want the two to work well together.

## Plan

1. In-game testing of my current scripts
2. The core
3. My scripts moved over, one at a time
4. Opening it up to other creators

The plan is to release it for free.
