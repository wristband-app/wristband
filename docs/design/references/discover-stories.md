# Recent show photos

Discover keeps the wordmark, search and activity bell from V4Home. Place
one horizontal row above the newest post. Keep Explore as the map.

## Row

Use the **Discover stories** preview in StoryRow.swift as the visual reference.
Align “Recent show photos” with the card margins. Each 64-point circle uses
the first public photo for one show. The orange outline identifies a tappable
album and stays the same after viewing. Show the artist below it, falling back
to the event name. VoiceOver announces the show and venue. At accessibility
sizes widen the label and let it wrap.

The row contains up to 12 shows from the past seven days that match the
viewer’s genres. Show public photos from any eligible attendee. Hide the
entire row when no genres are selected, no shows qualify or the service
is unavailable. Keep the regular feed usable throughout.

## Viewer

Use **Show story · AX5** in StoryViewer.swift to check the largest type size.
Keep Close and Open show reachable while the image and details scroll.
Fit the original photo without cropping. Swipe or use the arrows to move
through up to four photos. There is no timer, so the viewer can read at
their own pace. A failed photo offers Retry. Opening the show dismisses
the viewer and pushes event detail. Closing returns to the feed.

This version supports still photos. Video and tracked viewing history are
outside this release.
