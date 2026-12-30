// Pretends to be Spotify, so the whole chain can be tested without playing music.
// swift fake-spotify.swift "Title" "Artist" "Album" lengthSeconds positionSeconds Playing|Paused|Stopped
import Foundation
let a = CommandLine.arguments
DistributedNotificationCenter.default().postNotificationName(.init("com.spotify.client.PlaybackStateChanged.test"), object: "com.spotify.client", userInfo: [
    "Name": a[1], "Artist": a[2], "Album": a[3], "Duration": Int(Double(a[4])! * 1000),
    "Playback Position": Double(a[5])!, "Player State": a[6], "Track ID": "spotify:track:test-" + a[1],
], deliverImmediately: true)
RunLoop.main.run(until: Date().addingTimeInterval(0.3))
