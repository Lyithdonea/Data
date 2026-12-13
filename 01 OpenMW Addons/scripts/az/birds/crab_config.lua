-- Half scale and one HP are set on the native creature, not randomized here.
return {
    enabled=true, maxAlive=4, maxPerVisit=5,
    firstDelay=.7, spawnInterval=1.1, attempts=20,
    spawnDistance={550,1700}, cameraMargin=120, spacing=140,
    minHeight=14, maxHeight=260, maxStep=19, maxPlayerHeightDifference=380,
    travelDistance={65,145}, wanderRadius=210, travelPause={2.7,4.4}, checkInterval=.22,
}
