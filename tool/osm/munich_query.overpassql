[out:json][timeout:180];
area["name"="München"]["boundary"="administrative"]["admin_level"="6"]->.m;
(
 nwr(area.m)["amenity"~"^(cafe|bar|pub|biergarten|restaurant|nightclub|ice_cream|theatre|cinema|arts_centre)$"]["name"];
 nwr(area.m)["tourism"~"^(museum|gallery|viewpoint|attraction)$"]["name"];
 nwr(area.m)["leisure"~"^(park|sports_centre|fitness_centre|beach_resort|garden)$"]["name"];
 nwr(area.m)["shop"~"^(bakery|coffee)$"]["name"];
 nwr(area.m)["sport"="climbing"]["name"];
);
out center tags;
