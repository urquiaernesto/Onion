//! Replaces `src/common/utils/udp.c` and `udp.h`: one message to a UDP
//! server, RetroArch's command port in practice, and its answer when one is
//! wanted.
//!
//! Before the message goes a ping, `VERSION`, that the server has to answer
//! within a tenth of a second. A try that fails is made again, three in all,
//! with half a second after each.
//!
//! Addresses and messages are bytes here as they are in the C.

use std::io::Write;
use std::net::{Ipv4Addr, SocketAddrV4};
use std::os::fd::OwnedFd;
use std::thread;
use std::time::Duration;

use rustix::io::Errno;
use rustix::net::sockopt::{Timeout, set_socket_timeout};
use rustix::net::{AddressFamily, RecvFlags, SendFlags, SocketType, recv, sendto, socket};

const PING_TIMEOUT_MS: u64 = 100;
const MAX_RETRIES: u32 = 3;
const RETRY_DELAY_MS: u64 = 500;
const RECV_TIMEOUT_MS: u64 = 60000;

/// No datagram is longer than this, so a buffer of this size receives what
/// a larger one would.
const MAX_DATAGRAM: usize = 65536;

/// The C's `perror`: the message, then what the error is called, on stderr.
fn perror(message: &str, error: Errno) {
    let error = std::io::Error::from(error).to_string();
    // Rust adds " (os error <n>)" to the C library's text.
    let text = error
        .rfind(" (os error ")
        .map_or(&error[..], |end| &error[..end]);
    eprint(format_args!("{message}: {text}\n"));
}

/// stderr is log: a failed write is nobody's error.
fn eprint(text: std::fmt::Arguments<'_>) {
    let _ = std::io::stderr().write_all(text.to_string().as_bytes());
}

/// The socket is closed when it is dropped, where the C calls `close`.
fn _init_socket(ip_address: &[u8], port: i32) -> Option<(OwnedFd, SocketAddrV4)> {
    let socket_fd = match socket(AddressFamily::INET, SocketType::DGRAM, None) {
        Ok(socket_fd) => socket_fd,
        Err(error) => {
            perror("Socket creation failed", error);
            return None;
        }
    };

    // What `inet_pton` takes: four numbers with dots, in decimal, with no
    // zero in front. A name is not looked up.
    let Some(address) = std::str::from_utf8(ip_address)
        .ok()
        .and_then(|address| address.parse::<Ipv4Addr>().ok())
    else {
        // The C calls `perror` after a function that sets no error, and
        // this is what it prints.
        eprint(format_args!("Invalid IP address: Success\n"));
        return None;
    };

    // `htons` keeps the low 16 bits of the port and drops the rest.
    Some((socket_fd, SocketAddrV4::new(address, port as u16)))
}

fn _ping_socket(socket_fd: &OwnedFd, server_address: &SocketAddrV4) -> i32 {
    let ping_message = b"VERSION";
    let mut response = [0; 32];

    // Set receive timeout
    let timeout = Duration::from_millis(PING_TIMEOUT_MS);
    if let Err(error) = set_socket_timeout(socket_fd, Timeout::Recv, Some(timeout)) {
        perror("Failed to set socket receive timeout", error);
        return -1;
    }

    // Send ping message
    if let Err(error) = sendto(socket_fd, ping_message, SendFlags::empty(), server_address) {
        perror("Failed to send ping", error);
        return -1;
    }

    // Wait for response: any datagram is one, whoever sent it.
    if let Err(error) = recv(socket_fd, &mut response[..], RecvFlags::empty()) {
        if error == Errno::WOULDBLOCK || error == Errno::AGAIN {
            eprint(format_args!("Ping timeout\n"));
        } else {
            perror("Failed to receive ping response", error);
        }
        return -1;
    }

    0
}

fn _udp_send(ip_address: &[u8], port: i32, message: &[u8]) -> i32 {
    let Some((socket_fd, server_address)) = _init_socket(ip_address, port) else {
        return -1;
    };

    if _ping_socket(&socket_fd, &server_address) == -1 {
        return -1;
    }

    if let Err(error) = sendto(&socket_fd, message, SendFlags::empty(), &server_address) {
        perror("Failed to send data", error);
        return -1;
    }

    0
}

fn _udp_send_receive(
    ip_address: &[u8],
    port: i32,
    message: &[u8],
    response: &mut Vec<u8>,
    response_size: usize,
) -> i32 {
    let Some((socket_fd, server_address)) = _init_socket(ip_address, port) else {
        return -1;
    };

    if _ping_socket(&socket_fd, &server_address) == -1 {
        return -1;
    }

    if let Err(error) = sendto(&socket_fd, message, SendFlags::empty(), &server_address) {
        perror("Failed to send data", error);
        return -1;
    }

    // Set a longer timeout for receiving the response
    let timeout = Duration::from_millis(RECV_TIMEOUT_MS);
    if let Err(error) = set_socket_timeout(&socket_fd, Timeout::Recv, Some(timeout)) {
        perror("Failed to set socket receive timeout", error);
        return -1;
    }

    response.clear();
    response.resize(response_size.min(MAX_DATAGRAM), 0);
    match recv(&socket_fd, &mut response[..], RecvFlags::empty()) {
        Ok((bytes_received, _)) => response.truncate(bytes_received),
        Err(error) => {
            response.clear();
            perror("Failed to receive data", error);
            return -1;
        }
    }

    0
}

/// Sends `message` to the UDP server at `ip_address` and `port`, once the
/// server has answered a ping. Returns 0, or -1 when three tries failed.
///
/// The address is four numbers with dots. Only the low 16 bits of the port
/// count.
pub fn udp_send(ip_address: &[u8], port: i32, message: &[u8]) -> i32 {
    for _attempt in 0..MAX_RETRIES {
        if _udp_send(ip_address, port, message) == 0 {
            return 0; // Success
        }
        thread::sleep(Duration::from_millis(RETRY_DELAY_MS)); // Delay before retrying
    }
    -1 // Failed after retries
}

/// Sends `message` as [`udp_send`] does and waits up to a minute for an
/// answer: the next datagram that arrives, whoever sent it. Returns 0 with
/// the answer in `response`, cut to `response_size` bytes, or -1 when three
/// tries failed.
///
/// The C writes the answer into a buffer of `response_size` bytes and a NUL
/// after it, which is one byte past the buffer when the answer fills it.
/// Here `response` is the answer and nothing else.
pub fn udp_send_receive(
    ip_address: &[u8],
    port: i32,
    message: &[u8],
    response: &mut Vec<u8>,
    response_size: usize,
) -> i32 {
    for _attempt in 0..MAX_RETRIES {
        if _udp_send_receive(ip_address, port, message, response, response_size) == 0 {
            return 0; // Success
        }
        thread::sleep(Duration::from_millis(RETRY_DELAY_MS)); // Delay before retrying
    }
    -1 // Failed after retries
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::net::UdpSocket;
    use std::thread::{self, JoinHandle};
    use std::time::{Duration, Instant};

    /// The other end: a server on a port of its own that answers each
    /// datagram with the reply of the same position, `None` for no answer,
    /// and gives back what it received once nothing has come for a while.
    struct Server {
        port: i32,
        received: JoinHandle<Vec<String>>,
    }

    impl Server {
        fn start(replies: &[Option<&str>]) -> Self {
            let socket = UdpSocket::bind("127.0.0.1:0").unwrap();
            let port = i32::from(socket.local_addr().unwrap().port());
            let replies: Vec<Option<String>> = replies
                .iter()
                .map(|reply| reply.map(str::to_owned))
                .collect();
            let received = thread::spawn(move || {
                // Longer than the wait between two tries.
                socket
                    .set_read_timeout(Some(Duration::from_millis(1500)))
                    .unwrap();
                let mut replies = replies.into_iter();
                let mut received = Vec::new();
                let mut datagram = [0; 1024];
                while let Ok((length, sender)) = socket.recv_from(&mut datagram) {
                    received.push(String::from_utf8(datagram[..length].to_vec()).unwrap());
                    if let Some(Some(reply)) = replies.next() {
                        socket.send_to(reply.as_bytes(), sender).unwrap();
                    }
                }
                received
            });
            Server { port, received }
        }

        fn received(self) -> Vec<String> {
            self.received.join().unwrap()
        }
    }

    #[test]
    fn a_message_goes_out_after_a_ping_that_is_answered() {
        let server = Server::start(&[Some("1.16.0\n")]);

        assert_eq!(udp_send(b"127.0.0.1", server.port, b"PAUSE_TOGGLE"), 0);

        assert_eq!(server.received(), ["VERSION", "PAUSE_TOGGLE"]);
    }

    #[test]
    fn a_ping_never_answered_is_tried_three_times_and_the_message_never_sent() {
        let server = Server::start(&[]);
        let start = Instant::now();

        assert_eq!(udp_send(b"127.0.0.1", server.port, b"QUIT"), -1);

        // Three waits of 100 ms for the answer, and 500 ms after each.
        assert!(start.elapsed() >= Duration::from_millis(1800));
        assert_eq!(server.received(), ["VERSION", "VERSION", "VERSION"]);
    }

    #[test]
    fn each_try_starts_over_with_a_new_ping() {
        let server = Server::start(&[None, Some("pong")]);

        assert_eq!(udp_send(b"127.0.0.1", server.port, b"QUIT"), 0);

        assert_eq!(server.received(), ["VERSION", "VERSION", "QUIT"]);
    }

    #[test]
    fn an_address_that_is_not_four_numbers_with_dots_fails_and_sends_nothing() {
        let server = Server::start(&[Some("pong")]);

        for address in ["localhost", "127.1", "127.0.0.01", "", "127.0.0.1 "] {
            let start = Instant::now();
            assert_eq!(udp_send(address.as_bytes(), server.port, b"QUIT"), -1);
            assert!(start.elapsed() >= Duration::from_millis(1500));
        }

        assert_eq!(server.received(), Vec::<String>::new());
    }

    #[test]
    fn only_the_low_16_bits_of_the_port_count() {
        let server = Server::start(&[Some("pong"), None, Some("pong")]);

        assert_eq!(udp_send(b"127.0.0.1", server.port + 65536, b"ABOVE"), 0);
        assert_eq!(udp_send(b"127.0.0.1", server.port - 65536, b"BELOW"), 0);

        assert_eq!(server.received(), ["VERSION", "ABOVE", "VERSION", "BELOW"]);
    }

    #[test]
    fn the_answer_is_the_datagram_that_follows_the_message() {
        let server = Server::start(&[Some("pong"), Some("GET_STATUS PLAYING gba,zelda")]);
        let mut response = Vec::new();

        let status = udp_send_receive(b"127.0.0.1", server.port, b"GET_STATUS", &mut response, 128);

        assert_eq!(status, 0);
        assert_eq!(response, b"GET_STATUS PLAYING gba,zelda");
        assert_eq!(server.received(), ["VERSION", "GET_STATUS"]);
    }

    #[test]
    fn an_answer_longer_than_asked_is_cut() {
        let server = Server::start(&[Some("pong"), Some("0123456789"), Some("pong"), Some("0123")]);
        let mut response = Vec::new();

        assert_eq!(
            udp_send_receive(b"127.0.0.1", server.port, b"FIRST", &mut response, 4),
            0
        );
        assert_eq!(response, b"0123");
        assert_eq!(
            udp_send_receive(b"127.0.0.1", server.port, b"SECOND", &mut response, 4),
            0
        );
        assert_eq!(response, b"0123");
    }

    #[test]
    fn the_answer_replaces_what_the_response_held() {
        let server = Server::start(&[Some("pong"), Some("ok")]);
        let mut response = b"left from before".to_vec();

        assert_eq!(
            udp_send_receive(b"127.0.0.1", server.port, b"GET_STATUS", &mut response, 64),
            0
        );
        assert_eq!(response, b"ok");
    }

    #[test]
    fn with_no_answer_to_the_ping_nothing_is_received() {
        let server = Server::start(&[]);
        let mut response = Vec::new();

        assert_eq!(
            udp_send_receive(b"127.0.0.1", server.port, b"GET_STATUS", &mut response, 64),
            -1
        );

        assert_eq!(server.received(), ["VERSION", "VERSION", "VERSION"]);
    }
}
