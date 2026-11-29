# client-test

Test client for rcc-server. It SETs then GETs a new key (`client-test:<n>`, random 20-letter value) every interval and prints each result. It keeps running across node restarts and failovers.

It works with any RESP-compatible server (such as Redis or Valkey), not only rcc-server.

## Build

```bash
cargo build --release
```

## Commands

```
client-test direct <host:port> [interval_ms]
client-test sentinel <master-name> <host:port,host:port,...> [interval_ms]
client-test cluster <host:port,host:port,...> [interval_ms]
```

- `interval_ms` defaults to 1000.
- An address can also be a full url: `redis://<user>:<password>@host:port`.

### Direct

One fixed node. Reconnects to the same node after an error.

```bash
client-test direct 127.0.0.1:7001
client-test direct 127.0.0.1:7001 200
```

### Sentinel

Asks the sentinels for the master of `<master-name>`. After an error it asks again, so it follows a failover.

- Use the sentinel ports (data port + 20000), not the data ports.
- The master group must be named first: `SENTINEL MONITOR <master-name> <ip> <port> <quorum>` (`start_1m2r.sh` names it `mymaster`).

```bash
client-test sentinel mymaster 127.0.0.1:27001,127.0.0.1:27002,127.0.0.1:27003
```

### Cluster

Cluster mode: each key goes to the master owning its slot (follows `MOVED`). Any node(s) of the cluster can be given.

```bash
client-test cluster 127.0.0.1:7001,127.0.0.1:7002
```

## Start test nodes

`scripts/` starts rcc-server nodes for each mode (ports 7001+, `BASE_PORT` to change). Run from a dir that has `rcc-server` and `rcc-utility`, or pass `server=<path> utility=<path>`. Node folders (`rcc-node-<port>`) are created in the current dir.

| Script | Nodes | Client |
|---|---|---|
| `scripts/start_1node.sh` | 1 node | `client-test direct 127.0.0.1:7001` |
| `scripts/start_1m2r.sh` | 1 master, 2 replicas, sentinel name `mymaster` | `client-test sentinel mymaster 127.0.0.1:27001,127.0.0.1:27002,127.0.0.1:27003` |
| `scripts/start_2m.sh` | 2 masters | `client-test cluster 127.0.0.1:7001,127.0.0.1:7002` |
| `scripts/start_2m4r.sh` | 2 masters, 2 replicas each | `client-test cluster 127.0.0.1:7001,127.0.0.1:7002` |
| `scripts/stop_nodes.sh [clean]` | stops them, `clean` deletes their folders | |

Failover test (sentinel): start `start_1m2r.sh`, run the sentinel client, then kill the master (7001). The client gets one error, then connects to the new master.

## Sample output

```
sentinels ["redis://127.0.0.1:27001", "redis://127.0.0.1:27002", "redis://127.0.0.1:27003"], master name mymaster
connected to 127.0.0.1:7001
1 SET/GET client-test:1 ok
2 SET/GET client-test:2 ok
3 error: broken pipe
sentinel lookup failed: Connection refused (os error 111)
connected to 127.0.0.1:7002
4 SET/GET client-test:4 ok
```

## Trademarks

Redis is a registered trademark of Redis Ltd. Valkey is a trademark of the Linux Foundation. client-test is not affiliated with, endorsed by or sponsored by either. The names are used only to describe protocol and client compatibility.
