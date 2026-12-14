-- The native record uses 0.5 scale and 1 HP; the mesh is baked to 60% for a final 0.3 size.
return {
    enabled=true, maxAlive=4, maxPerVisit=5,
    firstDelay=2.1, spawnInterval=3.3, attempts=20,
    spawnDistance={550,1700}, cameraMargin=120, spacing=140,
    minHeight=14, maxHeight=260, maxStep=19, maxPlayerHeightDifference=380,
    travelDistance={65,145}, wanderRadius=210, travelPause={2.7,4.4}, checkInterval=.22,
}
