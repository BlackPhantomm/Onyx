# Testing

The tests start a real FasterMP server with Onyx on it, and FasterMP's test bots
join. Only the game is missing, so what players see still needs a check in game.

You need Node.js 22.13 or later and FasterMP's server, build 199 or later:

```
git clone https://git.gtahub.st/FasterMP/FasterMP
cd FasterMP
cargo build --release -p sixm-server
```

Then, in this repo:

```
SIXM_SERVER=../FasterMP/target/release/sixm-server node --test tests/*.test.mjs
```

`VERBOSE=1` shows what the server writes.
