import QtQuick
import "../BeyondUI"

SocialFeed {
    network: "mastodon"; title: "Mastodon"; accent: "#8c8dff"
    hint: "servidor.social  o  servidor#etiqueta"
    presets: [{label: Theme.tr("Noticias"), source: "mastodon.social#news"}, {label: "fosstodon", source: "fosstodon.org"},
              {label: "mas.to", source: "mas.to"}]
}
