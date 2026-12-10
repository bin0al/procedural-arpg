class_name NetTransport
extends RefCounted
## Opens the MultiplayerPeer for a session and hides which transport carries it (Q1).
## Game code calls host() or join(), waits for `opened`, assigns the peer to its
## MultiplayerAPI and from then on talks only to the MultiplayerAPI. Call poll() every
## frame until close(): transports with an out-of-band step (WebRTC signaling) do that
## work there. The MultiplayerAPI polls the peer itself.
##
## Written for the E2 transport spike; E3/E4 decide what stays once Q11 is settled.

## The peer is ready to assign to a MultiplayerAPI. A joiner's peer may still be
## connecting; the MultiplayerAPI's connected_to_server signal says when it is done.
signal opened(peer: MultiplayerPeer)
## Setup failed, or the out-of-band link the session needs went away (signaling lost,
## lobby closed by the host).
signal failed(reason: String)

## What other players use to reach this session once it is hosted: an address and
## port, or a lobby code.
var session_code: String = ""


## Starts hosting. `opened` follows, possibly after signaling round trips.
func host() -> Error:
	return ERR_UNAVAILABLE


## Starts joining. `opened` follows, possibly after signaling round trips.
func join() -> Error:
	return ERR_UNAVAILABLE


func poll() -> void:
	pass


func close() -> void:
	pass


## Short label for logs and dev UIs, e.g. "ENet" or "WebRTC".
func kind() -> String:
	return "none"


## Whether this platform can use the transport at all.
func is_available() -> bool:
	return false
