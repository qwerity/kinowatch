#!/usr/bin/env python3
"""Rebuilds KinoWatch/Resources/netflix-movies.json, the app's list of Netflix movies.

TMDB doesn't record which movies are Netflix's, so the list comes from Wikidata: films since 2015 that Netflix alone
distributes, plus TMDB's few Netflix-produced ones. Needs TMDB_API_KEY in the environment (see .env.example).
Takes about two minutes.
"""

import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

OUTPUT = Path(__file__).resolve().parent.parent / "KinoWatch/Resources/netflix-movies.json"
NETFLIX_COMPANIES = "178464|185004|171251|145174|192478"
# Netflix originals with a second distributor on Wikidata: The Irishman, Marriage Story.
EXTRA_IDS = {398978, 492188}
MIN_VOTES = 10
MIN_EXPECTED = 1000
QUERY = """
SELECT DISTINCT ?tmdb WHERE {
  { SELECT ?film WHERE {
      ?film wdt:P750 wd:Q907311; wdt:P577 ?date .
      FILTER NOT EXISTS { ?film wdt:P750 ?other . FILTER(?other != wd:Q907311) }
    } GROUP BY ?film HAVING(MIN(?date) >= "2015-01-01T00:00:00Z"^^xsd:dateTime) }
  ?film wdt:P4947 ?tmdb .
}"""


def fetch(url, **query):
    request = urllib.request.Request(f"{url}?{urllib.parse.urlencode(query)}", headers={"User-Agent": "netflix-movie-list/1.0"})
    with urllib.request.urlopen(request, timeout=90) as response:
        return json.load(response)


def tmdb(path, **query):
    return fetch(f"https://api.themoviedb.org/3/{path}", api_key=os.environ["TMDB_API_KEY"], **query)


def wikidata_ids():
    rows = fetch("https://query.wikidata.org/sparql", format="json", query=QUERY)["results"]["bindings"]
    return {int(row["tmdb"]["value"]) for row in rows if row["tmdb"]["value"].isdigit()}


def company_ids():
    ids, page, pages = set(), 1, 1
    while page <= pages:
        result = tmdb("discover/movie", with_companies=NETFLIX_COMPANIES, page=page)
        ids |= {movie["id"] for movie in result["results"]}
        page, pages = page + 1, result["total_pages"]
    return ids


def details(movie_id):
    """The list entry for a movie, or None if TMDB no longer has it."""
    try:
        movie = tmdb(f"movie/{movie_id}")
    except urllib.error.HTTPError as error:
        if error.code == 404:
            return None
        raise
    return {"id": movie_id, "date": movie["release_date"] or "", "rating": round(movie["vote_average"], 1), "votes": movie["vote_count"]}


def main():
    if not os.environ.get("TMDB_API_KEY"):
        sys.exit("Set TMDB_API_KEY first: set -a; source .env; set +a")
    ids = wikidata_ids() | company_ids() | EXTRA_IDS
    with ThreadPoolExecutor(16) as pool:
        movies = [movie for movie in pool.map(details, sorted(ids)) if movie and movie["votes"] >= MIN_VOTES]
    if len(movies) < MIN_EXPECTED:
        sys.exit(f"Only {len(movies)} movies found; keeping the current list")
    movies.sort(key=lambda movie: -movie["votes"])
    OUTPUT.parent.mkdir(exist_ok=True)
    OUTPUT.write_text("[\n" + ",\n".join(json.dumps(movie, separators=(",", ":")) for movie in movies) + "\n]\n")
    print(f"Wrote {len(movies)} movies to {OUTPUT}")


if __name__ == "__main__":
    main()
