# Testing

The tests start a real FasterMP server with Onyx on it, and FasterMP's test bots
join. Only the game is missing, so what players see still needs a check in game.

You need Node.js 22.13 or later and FasterMP's server:

```
git clone https://github.com/traidy2222/FasterMP
cd FasterMP
cargo build --release -p sixm-server
```

Then, in this repo:

```
SIXM_SERVER=../FasterMP/target/release/sixm-server node --test tests/core.test.mjs
```

`VERBOSE=1` shows what the server writes.
