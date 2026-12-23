# Mini Movie Watchlist
 
An iOS app for tracking movies you want to watch, built with SwiftUI and the TMDB API.
 
## Features
 
- Search movies through the TMDB API to fill in the title, year, genre, and poster
- Split lists for movies to watch and movies already watched
- Filter by genre and sort by recently added, top rated, or A–Z
- Mark movies as high priority and rate the ones you've watched
- Saves your list on the device with Codable and UserDefaults
 
## Tech Stack
 
Swift, SwiftUI, async/await, URLSession, TMDB API
 
## Run Locally
 
1. Get a free API key from [TMDB](https://www.themoviedb.org/settings/api).
2. In the project's root folder (next to `Mini_Movie_Watchlist.xcodeproj`), create a file named `Secrets.swift` and add your key:
 
```swift
let tmdbAPIKey = "your_api_key"
```
 
3. Open `Mini_Movie_Watchlist.xcodeproj` in Xcode and run the app on a simulator or iPhone.
 
`Secrets.swift` is listed in `.gitignore`, so your key is never committed.
 
