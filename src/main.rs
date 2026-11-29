use std::{hash::{BuildHasher, RandomState}, time::Duration};

use redis::{
    AsyncCommands, Client, RedisResult,
    aio::ConnectionManager,
    cluster::ClusterClient,
    sentinel::{SentinelClient, SentinelServerType},
};

// host:port -> redis://host:port, a full url is kept
fn to_urls(nodes: &str) -> Vec<String> {
    nodes
        .split(',')
        .map(|n| if n.contains("redis://") { n.to_string() } else { format!("redis://{}", n) })
        .collect()
}

// SET then GET a new key every interval
// `client-test direct <host:port> [interval_ms]`
// `client-test sentinel <master-name> <host:port,host:port,...> [interval_ms]`
// `client-test cluster <host:port,host:port,...> [interval_ms]`
#[tokio::main(flavor = "current_thread")]
async fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let interval_at = |i: usize| Duration::from_millis(args.get(i).and_then(|v| v.parse().ok()).unwrap_or(1000));
    match args.first().map(String::as_str) {
        Some("sentinel") => {
            let (Some(name), Some(nodes)) = (args.get(1), args.get(2)) else {
                eprintln!("usage: client-test sentinel <master-name> <host:port,...> [interval_ms]");
                std::process::exit(2);
            };
            run_sentinel(name, to_urls(nodes), interval_at(3)).await
        }
        Some("cluster") => {
            let Some(nodes) = args.get(1) else {
                eprintln!("usage: client-test cluster <host:port,...> [interval_ms]");
                std::process::exit(2);
            };
            run_cluster(to_urls(nodes), interval_at(2)).await
        }
        _ => {
            let Some(node) = args.get(1) else {
                eprintln!("usage: client-test direct <host:port> [interval_ms]");
                std::process::exit(2);
            };
            run_direct(&to_urls(node)[0], interval_at(2)).await
        }
    }
}

// a fixed server, ConnectionManager reconnects by itself after an error
async fn run_direct(url: &str, interval: Duration) {
    let client = Client::open(url).expect("bad redis url");
    let mut conn = loop {
        match client.get_connection_manager().await {
            Ok(c) => break c,
            Err(e) => println!("connect failed: {}", e),
        }
        tokio::time::sleep(interval).await;
    };
    println!("connected to {}", url);
    for n in 1u64.. {
        let (key, value) = next_key_value(n);
        let res: RedisResult<Option<String>> = async {
            conn.set::<_, _, ()>(&key, &value).await?;
            conn.get(&key).await
        }
        .await;
        report(n, &key, &value, res);
        tokio::time::sleep(interval).await;
    }
}

// the master the sentinels name, asked again after an error (follows a failover)
async fn run_sentinel(name: &str, urls: Vec<String>, interval: Duration) {
    println!("sentinels {:?}, master name {}", urls, name);
    let mut sentinel =
        SentinelClient::build(urls, name.to_string(), None, SentinelServerType::Master).expect("bad sentinel config");
    let mut conn = sentinel_connect(&mut sentinel, interval).await;
    for n in 1u64.. {
        let (key, value) = next_key_value(n);
        let res: RedisResult<Option<String>> = async {
            conn.set::<_, _, ()>(&key, &value).await?;
            conn.get(&key).await
        }
        .await;
        if !report(n, &key, &value, res) {
            conn = sentinel_connect(&mut sentinel, interval).await;
        }
        tokio::time::sleep(interval).await;
    }
}

async fn sentinel_connect(sentinel: &mut SentinelClient, interval: Duration) -> ConnectionManager {
    loop {
        match sentinel.async_get_client().await {
            Ok(client) => match client.get_connection_manager().await {
                Ok(c) => {
                    println!("connected to {}", client.get_connection_info().addr());
                    return c;
                }
                Err(e) => println!("connect failed: {}", e),
            },
            Err(e) => println!("sentinel lookup failed: {}", e),
        }
        tokio::time::sleep(interval).await;
    }
}

// cluster mode, keys routed by slot (follows MOVED), reconnects nodes by itself
async fn run_cluster(urls: Vec<String>, interval: Duration) {
    println!("cluster seed nodes {:?}", urls);
    let cluster = ClusterClient::new(urls).expect("bad cluster config");
    let mut conn = loop {
        match cluster.get_async_connection().await {
            Ok(c) => break c,
            Err(e) => println!("connect failed: {}", e),
        }
        tokio::time::sleep(interval).await;
    };
    println!("connected to cluster");
    for n in 1u64.. {
        let (key, value) = next_key_value(n);
        let res: RedisResult<Option<String>> = async {
            conn.set::<_, _, ()>(&key, &value).await?;
            conn.get(&key).await
        }
        .await;
        report(n, &key, &value, res);
        tokio::time::sleep(interval).await;
    }
}

fn next_key_value(n: u64) -> (String, String) {
    let mut r = BuildHasher::hash_one(&RandomState::new(), n);
    let value = (0..20)
        .map(|_| {
            let c = (b'a' + (r % 26) as u8) as char;
            r /= 26;
            c
        })
        .collect();
    (format!("client-test:{}", n), value)
}

// prints the result, false on an error
fn report(n: u64, key: &str, value: &str, res: RedisResult<Option<String>>) -> bool {
    match res {
        Ok(Some(got)) if got == value => println!("{} SET/GET {} ok", n, key),
        Ok(got) => println!("{} GET {} mismatch: want {}, got {:?}", n, key, value, got),
        Err(e) => {
            println!("{} error: {}", n, e);
            return false;
        }
    }
    true
}
