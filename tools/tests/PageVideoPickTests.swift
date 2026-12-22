@main
struct PageVideoPickTests {
    static func main() {
        // A playing preview or advert loses to the page's own video, paused or smaller.
        let preview = PageVideoPick.rank(duration: 6, width: 352, playing: true, area: 500_000)
        let advert = PageVideoPick.rank(duration: 0, width: 314, playing: true, area: 90_000)
        let main = PageVideoPick.rank(duration: 1800, width: 2880, playing: false, area: 80_000)
        precondition(main > preview && main > advert)
        // Among whole videos, the one playing.
        precondition(PageVideoPick.rank(duration: 600, width: 1280, playing: true, area: 1) > main)
        // Not loaded yet: not taken for a clip.
        precondition(!PageVideoPick.isClip(duration: 0, width: 0))
        print("page video pick tests passed")
    }
}
