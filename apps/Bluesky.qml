import QtQuick
import "../BeyondUI"

SocialFeed {
    network: "bluesky"; title: "Bluesky"; accent: "#4fa8ff"
    hint: "@usuario.bsky.social"
    presets: [{label: Theme.tr("Popular"), source: ""}]
}
