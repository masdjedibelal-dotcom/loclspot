[out:json][timeout:180];
[bbox:48.061,11.360,48.248,11.723];
(
 nwr["amenity"~"^(cafe|bar|pub|biergarten|restaurant|nightclub|ice_cream|theatre|cinema|arts_centre)$"]["name"];
 nwr["tourism"~"^(museum|gallery|viewpoint|attraction)$"]["name"];
 nwr["leisure"~"^(park|sports_centre|fitness_centre|beach_resort|garden)$"]["name"];
 nwr["shop"~"^(bakery|coffee)$"]["name"];
 nwr["sport"="climbing"]["name"];
);
out center tags;
