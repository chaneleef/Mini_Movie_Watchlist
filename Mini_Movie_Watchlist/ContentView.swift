import SwiftUI
import UIKit
import CoreText

// Paste your free TMDB "API Key" (the short one) between the quotes.
let tmdbAPIKey = "..."

let genres = ["Action", "Comedy", "Drama", "Horror", "Romance", "Sci-Fi", "Thriller", "Animation", "Fantasy", "Documentary", "Other"]

// Codable lets us turn movies into data that can be saved on the phone
struct Movie: Identifiable, Codable {
    var id = UUID()
    var title: String
    var genre: String
    var isHighPriority: Bool
    var isWatched: Bool
    var rating: Int            // only shown once the movie is watched
    var tmdbID: Int? = nil     // set when picked from search results
    var year: String? = nil
    var posterURL: URL? = nil
}

enum SortOption: String, CaseIterable {
    case newest = "Recently Added"
    case topRated = "Top Rated"
    case alphabetical = "A–Z"
}

// MARK: - TMDB search

struct TMDBResponse: Decodable {
    let results: [TMDBMovie]
}

struct TMDBMovie: Decodable, Identifiable {
    let id: Int
    let title: String
    let releaseDate: String?
    let posterPath: String?
    let genreIds: [Int]?

    // The first TMDB genre that's also in our list, or "Other" if none match
    var genre: String {
        let names = [
            28: "Action", 35: "Comedy", 18: "Drama", 27: "Horror",
            10749: "Romance", 878: "Sci-Fi", 53: "Thriller",
            16: "Animation", 14: "Fantasy", 99: "Documentary"
        ]
        return (genreIds ?? []).compactMap { names[$0] }.first ?? "Other"
    }

    var year: String? {
        guard let releaseDate, releaseDate.count >= 4 else { return nil }
        return String(releaseDate.prefix(4))
    }

    var posterURL: URL? {
        guard let posterPath else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/w500\(posterPath)")
    }
}

struct TMDBError: Error {
    let message: String
}

func searchTMDB(for title: String) async throws -> [TMDBMovie] {
    if tmdbAPIKey == "YOUR_API_KEY" {
        throw TMDBError(message: "Add your TMDB API key at the top of ContentView.swift.")
    }

    var components = URLComponents(string: "https://api.themoviedb.org/3/search/movie")!
    components.queryItems = [
        URLQueryItem(name: "api_key", value: tmdbAPIKey),
        URLQueryItem(name: "query", value: title)
    ]
    guard let url = components.url else { return [] }

    let (data, response) = try await URLSession.shared.data(from: url)
    if let http = response as? HTTPURLResponse, http.statusCode != 200 {
        print("TMDB error \(http.statusCode): \(String(decoding: data, as: UTF8.self))")
        throw TMDBError(message: http.statusCode == 401
            ? "TMDB didn't accept your API key."
            : "TMDB had a problem (error \(http.statusCode)).")
    }

    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(TMDBResponse.self, from: data).results
}

// MARK: - Main screen

struct ContentView: View {
    @State private var movies: [Movie] = ContentView.loadMovies()
    @State private var showingWatched = false
    @State private var genreFilter = "All Genres"
    @State private var sortOption = SortOption.newest
    @State private var showingAddMovie = false
    @State private var movieToEdit: Movie?
    @AppStorage("appearance") private var appearance = "System"
    @Environment(\.colorScheme) private var colorScheme

    let columns = [GridItem(.adaptive(minimum: 150), spacing: 16, alignment: .top)]

    // "Top Rated" only makes sense for movies you've watched
    var availableSorts: [SortOption] {
        showingWatched ? SortOption.allCases : [.newest, .alphabetical]
    }

    var currentSort: SortOption {
        availableSorts.contains(sortOption) ? sortOption : .newest
    }

    var displayedMovies: [Movie] {
        let filtered = movies.filter {
            $0.isWatched == showingWatched
                && (genreFilter == "All Genres" || $0.genre == genreFilter)
        }

        switch currentSort {
        case .newest:
            return filtered
        case .topRated:
            // Highest rating first; ties go in A–Z order
            return filtered.sorted {
                if $0.rating != $1.rating {
                    return $0.rating > $1.rating
                }
                return $0.title.lowercased() < $1.title.lowercased()
            }
        case .alphabetical:
            return filtered.sorted { $0.title.lowercased() < $1.title.lowercased() }
        }
    }

    var highPriorityCount: Int {
        displayedMovies.filter { $0.isHighPriority }.count
    }

    // For example: "WATCHED • HORROR • TOP RATED"
    var filterText: String {
        let list = showingWatched ? "Watched" : "Want to Watch"
        return "\(list) • \(genreFilter) • \(currentSort.rawValue)".uppercased()
    }

    var emptyMessage: String {
        if genreFilter != "All Genres" {
            return "No \(genreFilter) movies in this list."
        }
        return showingWatched
            ? "Nothing watched yet."
            : "No movies yet. Tap + to add one."
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    NewspaperHeader(message: filterText)

                    Picker("List", selection: $showingWatched) {
                        Text("Want to Watch").tag(false)
                        Text("Watched").tag(true)
                    }
                    .pickerStyle(.segmented)

                    HStack {
                        Picker("Genre", selection: $genreFilter) {
                            Text("All Genres").tag("All Genres")
                            ForEach(genres, id: \.self) { genre in
                                Text(genre).tag(genre)
                            }
                        }

                        Spacer()

                        Picker("Sort by", selection: Binding(
                            get: { currentSort },
                            set: { sortOption = $0 }
                        )) {
                            ForEach(availableSorts, id: \.self) { option in
                                Text(option.rawValue).tag(option)
                            }
                        }
                    }
                    .pickerStyle(.menu)

                    if displayedMovies.isEmpty {
                        Text(emptyMessage)
                            .font(.system(.body, design: .serif).italic())
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 60)
                    } else {
                        Text("\(displayedMovies.count) total • \(highPriorityCount) high priority")
                            .font(.system(.subheadline, design: .serif).italic())
                            .foregroundStyle(.secondary)

                        posterGrid
                    }
                }
                .padding()
            }
            .background(AppBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(
                        colorScheme == .dark ? "Light Mode" : "Dark Mode",
                        systemImage: colorScheme == .dark ? "sun.max.fill" : "moon.fill"
                    ) {
                        appearance = colorScheme == .dark ? "Light" : "Dark"
                        applyAppearance()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add Movie", systemImage: "plus") {
                        showingAddMovie = true
                    }
                }
            }
            .sheet(isPresented: $showingAddMovie) {
                MovieForm(
                    movie: nil,
                    allMovies: movies,
                    startAsWatched: showingWatched,
                    onSave: saveMovie
                )
            }
            .sheet(item: $movieToEdit) { movie in
                MovieForm(
                    movie: movie,
                    allMovies: movies,
                    startAsWatched: movie.isWatched,
                    onSave: saveMovie
                )
            }
        }
        .tint(.primary)
        .onAppear {
            applyAppearance()

            // Try again for any movie still missing its cover
            for movie in movies {
                loadPosterIfNeeded(for: movie)
            }
        }
    }

    // Sets light or dark for the whole app, including the add/edit form
    func applyAppearance() {
        let style: UIUserInterfaceStyle
        switch appearance {
        case "Light": style = .light
        case "Dark": style = .dark
        default: style = .unspecified   // follow the phone until the button is used
        }

        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = style
            }
        }
    }

    var posterGrid: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 20) {
            ForEach(displayedMovies) { movie in
                Button {
                    movieToEdit = movie
                } label: {
                    PosterView(movie: movie)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    if movie.isWatched {
                        Button("Move to Want to Watch", systemImage: "bookmark") {
                            var updatedMovie = movie
                            updatedMovie.isWatched = false
                            saveMovie(updatedMovie)
                        }
                    } else {
                        // Opens the form with Watched turned on, so you can rate it
                        Button("Mark as Watched", systemImage: "checkmark.circle") {
                            var updatedMovie = movie
                            updatedMovie.isWatched = true
                            movieToEdit = updatedMovie
                        }
                    }

                    Button("Delete", systemImage: "trash", role: .destructive) {
                        deleteMovie(movie)
                    }
                }
            }
        }
    }

    // Updates the movie if it's already in the list, otherwise adds it
    func saveMovie(_ movie: Movie) {
        if let index = movies.firstIndex(where: { $0.id == movie.id }) {
            movies[index] = movie
        } else {
            movies.insert(movie, at: 0)
        }

        saveToPhone()
        loadPosterIfNeeded(for: movie)
    }

    func deleteMovie(_ movie: Movie) {
        movies.removeAll { $0.id == movie.id }
        saveToPhone()
    }

    // If no search result was picked, use the first match's cover
    func loadPosterIfNeeded(for movie: Movie) {
        guard movie.posterURL == nil, movie.tmdbID == nil else { return }

        Task {
            do {
                guard let url = try await searchTMDB(for: movie.title).first?.posterURL else { return }

                // Make sure the movie wasn't changed while we were searching
                if let index = movies.firstIndex(where: { $0.id == movie.id }),
                   movies[index].title == movie.title,
                   movies[index].tmdbID == nil,
                   movies[index].posterURL == nil {
                    movies[index].posterURL = url
                    saveToPhone()
                }
            } catch {
                print("Could not load poster: \(error)")
            }
        }
    }

    // MARK: Saving

    func saveToPhone() {
        do {
            let data = try JSONEncoder().encode(movies)
            UserDefaults.standard.set(data, forKey: "movies")
        } catch {
            print("Could not save movies: \(error)")
        }
    }

    static func loadMovies() -> [Movie] {
        guard let data = UserDefaults.standard.data(forKey: "movies") else { return [] }

        do {
            return try JSONDecoder().decode([Movie].self, from: data)
        } catch {
            print("Could not load saved movies: \(error)")
            return []
        }
    }
}

// MARK: - Add / edit form

struct MovieForm: View {
    let movie: Movie?          // nil when adding a new movie
    let allMovies: [Movie]
    let onSave: (Movie) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var genre: String
    @State private var choseOwnGenre = false   // true once you change the genre yourself
    @State private var isHighPriority: Bool
    @State private var isWatched: Bool
    @State private var rating: Int

    // The match that was picked, and the title it goes with
    @State private var pickedTitle: String?
    @State private var pickedID: Int?
    @State private var pickedYear: String?
    @State private var pickedPosterURL: URL?

    @State private var results: [TMDBMovie] = []
    @State private var searchMessage: String?

    init(movie: Movie?, allMovies: [Movie], startAsWatched: Bool, onSave: @escaping (Movie) -> Void) {
        self.movie = movie
        self.allMovies = allMovies
        self.onSave = onSave

        // Start with the movie's current details, or defaults for a new one
        _title = State(initialValue: movie?.title ?? "")
        _genre = State(initialValue: movie?.genre ?? "Action")
        _isHighPriority = State(initialValue: movie?.isHighPriority ?? false)
        _isWatched = State(initialValue: startAsWatched)
        _rating = State(initialValue: movie?.rating ?? 3)
        _pickedTitle = State(initialValue: movie?.title)
        _pickedID = State(initialValue: movie?.tmdbID)
        _pickedYear = State(initialValue: movie?.year)
        _pickedPosterURL = State(initialValue: movie?.posterURL)
    }

    var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespaces)
    }

    // Typing a different title cancels the pick
    var hasPick: Bool {
        !trimmedTitle.isEmpty && pickedTitle == trimmedTitle
    }

    // Empty means "don't search"
    var searchText: String {
        hasPick ? "" : trimmedTitle
    }

    var isDuplicate: Bool {
        allMovies.contains { other in
            if other.id == movie?.id { return false }

            // Two different movies can share a title, so compare IDs when we have both
            if hasPick, let pickedID, let otherID = other.tmdbID {
                return pickedID == otherID
            }
            return other.title.lowercased() == trimmedTitle.lowercased()
        }
    }

    var isTitleValid: Bool {
        !trimmedTitle.isEmpty && !isDuplicate
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Movie title", text: $title)
                        .autocorrectionDisabled()

                    if isDuplicate {
                        Text("This movie is already in one of your lists.")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    if hasPick {
                        MatchRow(title: trimmedTitle, year: pickedYear, posterURL: pickedPosterURL)

                        Button("Choose a Different Match") {
                            pickedTitle = nil
                        }
                    }
                }

                if !searchText.isEmpty && (!results.isEmpty || searchMessage != nil) {
                    Section("Pick your movie") {
                        if let searchMessage {
                            Text(searchMessage)
                                .foregroundStyle(.secondary)
                        }

                        ForEach(results) { result in
                            Button {
                                pick(result)
                            } label: {
                                MatchRow(title: result.title, year: result.year, posterURL: result.posterURL)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Section {
                    Picker("Genre", selection: Binding(
                        get: { genre },
                        set: {
                            genre = $0
                            choseOwnGenre = true
                        }
                    )) {
                        ForEach(genres, id: \.self) { genre in
                            Text(genre)
                        }
                    }

                    Toggle("High Priority", isOn: $isHighPriority)
                        .tint(.gray)

                    Toggle("Watched", isOn: $isWatched)
                        .tint(.gray)

                    if isWatched {
                        Stepper("Rating: \(rating) ★", value: $rating, in: 1...5)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground(lightColor: Color(.systemGroupedBackground)))
            .navigationTitle(movie == nil ? "Add Movie" : "Edit Movie")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(movie == nil ? "Add" : "Save") {
                        save()
                    }
                    .disabled(!isTitleValid)
                }
            }
            // Runs again each time the search text changes
            .task(id: searchText) {
                await search()
            }
        }
    }

    func search() async {
        results = []
        searchMessage = nil
        guard searchText.count >= 2 else { return }

        do {
            // Wait for a pause in typing before searching
            try await Task.sleep(nanoseconds: 400_000_000)
            let matches = try await searchTMDB(for: searchText)
            guard !Task.isCancelled else { return }

            results = Array(matches.prefix(8))

            // Suggest the top match's genre for a new movie
            if movie == nil, !choseOwnGenre, let topMatch = results.first {
                genre = topMatch.genre
            }
            if results.isEmpty {
                searchMessage = "No matches found. You can still add it."
            }
        } catch {
            guard !Task.isCancelled else { return }
            print("Search failed: \(error)")
            searchMessage = (error as? TMDBError)?.message
                ?? "Search isn't working. Check your internet connection."
        }
    }

    func pick(_ result: TMDBMovie) {
        let resultTitle = result.title.trimmingCharacters(in: .whitespaces)
        title = resultTitle
        pickedTitle = resultTitle
        pickedID = result.id
        pickedYear = result.year
        pickedPosterURL = result.posterURL

        // Use TMDB's genre unless you already chose your own
        if !choseOwnGenre {
            genre = result.genre
        }
    }

    func save() {
        guard isTitleValid else { return }

        var savedMovie = movie ?? Movie(
            title: trimmedTitle,
            genre: genre,
            isHighPriority: isHighPriority,
            isWatched: isWatched,
            rating: rating
        )

        if hasPick {
            savedMovie.tmdbID = pickedID
            savedMovie.year = pickedYear
            savedMovie.posterURL = pickedPosterURL
        } else if savedMovie.title != trimmedTitle {
            // New title with no pick, so the old cover no longer applies
            savedMovie.tmdbID = nil
            savedMovie.year = nil
            savedMovie.posterURL = nil
        }

        savedMovie.title = trimmedTitle
        savedMovie.genre = genre
        savedMovie.isHighPriority = isHighPriority
        savedMovie.isWatched = isWatched
        savedMovie.rating = rating

        onSave(savedMovie)
        dismiss()
    }
}

// A small cover with the title and year, used in the form
struct MatchRow: View {
    let title: String
    let year: String?
    let posterURL: URL?

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: posterURL) { image in
                image
                    .resizable()
                    .scaledToFill()
            } placeholder: {
                Color.gray.opacity(0.25)
            }
            .frame(width: 44, height: 66)
            .clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                if let year {
                    Text(year)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Background

// Warm charcoal in dark mode instead of pure black
struct AppBackground: View {
    var lightColor = Color.white
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        (colorScheme == .dark
            ? Color(red: 0.149, green: 0.149, blue: 0.141)
            : lightColor)
            .ignoresSafeArea()
    }
}

// MARK: - Newspaper header

struct NewspaperHeader: View {
    let message: String

    var body: some View {
        VStack(spacing: 6) {
            Text("THE MOVIE WATCHLIST")
                .font(.custom("Baskerville-Bold", size: 40, relativeTo: .largeTitle))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)

            line

            Text(message)
                .font(.system(size: 12, design: .serif))
                .multilineTextAlignment(.center)

            VStack(spacing: 2) {
                line
                line
            }
        }
        .frame(maxWidth: .infinity)
    }

    var line: some View {
        Rectangle()
            .fill(.primary)
            .frame(height: 1)
    }
}

// MARK: - Poster

struct PosterView: View {
    let movie: Movie

    var accessibilityText: String {
        var text = "\(movie.title), \(movie.genre)"
        if movie.isWatched { text += ", \(movie.rating) stars" }
        if movie.isHighPriority { text += ", high priority" }
        return text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            cover

            Text(movie.title)
                .font(.system(.headline, design: .serif))
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            Text([movie.genre, movie.year].compactMap { $0 }.joined(separator: ", "))
                .font(.system(.caption, design: .serif).italic())
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    var cover: some View {
        Color.gray.opacity(0.2)
            .aspectRatio(2 / 3, contentMode: .fit)
            .overlay {
                AsyncImage(url: movie.posterURL) { image in
                    image
                        .resizable()
                        .scaledToFill()
                } placeholder: {
                    // Shown while loading, or if no cover was found
                    Image(systemName: "film")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                }
            }
            .overlay(alignment: .topTrailing) {
                if movie.isWatched {
                    HStack(spacing: 3) {
                        Image(systemName: "star.fill")
                        Text("\(movie.rating)")
                    }
                    .font(.system(.subheadline, design: .serif).bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(.black)
                }
            }
            .overlay(alignment: .topLeading) {
                if movie.isHighPriority {
                    Image(systemName: "flag.fill")
                        .font(.subheadline)
                        .foregroundStyle(.white)
                        .padding(7)
                        .background(.black)
                }
            }
            .clipShape(Rectangle())
            .border(.primary, width: 1)
    }
}

#Preview {
    ContentView()
}
