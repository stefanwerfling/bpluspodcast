import 'package:flutter/material.dart';

import 'models.dart';

/// A thematic category of the book-summary episodes.
class BookCategory {
  const BookCategory(this.id, this.icon, this.colors);

  /// 1-13 as in the BPlus classification; 0 = other episodes.
  final int id;
  final IconData icon;

  /// Gradient (start, end) used for cards and headers.
  final List<Color> colors;

  String get nameKey => 'cat$id';
}

/// One summarized book.
class Book {
  const Book(this.episode, this.title, this.author, this.category);
  final int episode;
  final String title;
  final String author;
  final int category;
}

const bookCategories = <BookCategory>[
  BookCategory(1, Icons.self_improvement, [
    Color(0xFF2E8B6E),
    Color(0xFF145A48),
  ]),
  BookCategory(2, Icons.psychology_alt, [Color(0xFF6C5CE7), Color(0xFF3B2F9E)]),
  BookCategory(3, Icons.diversity_3, [Color(0xFFE17055), Color(0xFFA8442E)]),
  BookCategory(4, Icons.rocket_launch, [Color(0xFF0984E3), Color(0xFF07508C)]),
  BookCategory(5, Icons.trending_up, [Color(0xFFD4A017), Color(0xFF8C6508)]),
  BookCategory(6, Icons.favorite, [Color(0xFFE84393), Color(0xFF9C1F5C)]),
  BookCategory(7, Icons.biotech, [Color(0xFF00A8A8), Color(0xFF006262)]),
  BookCategory(8, Icons.history_edu, [Color(0xFF9C6B3C), Color(0xFF5C3B1C)]),
  BookCategory(9, Icons.public, [Color(0xFF3867D6), Color(0xFF1E3A8A)]),
  BookCategory(10, Icons.balance, [Color(0xFF8E44AD), Color(0xFF52206A)]),
  BookCategory(11, Icons.mosque, [Color(0xFF16A085), Color(0xFF0B5E4E)]),
  BookCategory(12, Icons.memory, [Color(0xFF2D3436), Color(0xFF0E1314)]),
  BookCategory(13, Icons.school, [Color(0xFFF39C12), Color(0xFFB0650A)]),
];

/// Episodes that are not book summaries (history, politics, talks …).
const otherCategory = BookCategory(0, Icons.mic, [
  Color(0xFF546E7A),
  Color(0xFF263238),
]);

BookCategory categoryById(int id) =>
    bookCategories.firstWhere((c) => c.id == id, orElse: () => otherCategory);

/// The BPlus "Books by category" classification (122 episodes).
const books = <Book>[
  // 1. Personal Growth & Self-Development
  Book(1, 'Outliers', 'Malcolm Gladwell', 1),
  Book(11, 'Focus', 'Daniel Goleman', 1),
  Book(16, 'The Road to Character', 'David Brooks', 1),
  Book(28, 'The Formula', 'Albert-László Barabási', 1),
  Book(32, 'The Second Mountain', 'David Brooks', 1),
  Book(37, 'When', 'Daniel H. Pink', 1),
  Book(38, 'Essentialism', 'Greg McKeown', 1),
  Book(46, 'Range', 'David Epstein', 1),
  Book(47, 'Indistractable', 'Nir Eyal', 1),
  Book(51, 'The Happiness Hypothesis', 'Jonathan Haidt', 1),
  Book(74, 'Antifragile', 'Nassim Nicholas Taleb', 1),
  Book(110, 'Tiny Experiments', 'Anne-Laure Le Cunff', 1),
  Book(117, 'The Mattering Instinct', 'Rebecca Newberger Goldstein', 1),
  // 2. Psychology, Thinking & Decision-Making
  Book(6, 'The Black Swan', 'Nassim Nicholas Taleb', 2),
  Book(12, 'Blink', 'Malcolm Gladwell', 2),
  Book(
    14,
    'Factfulness',
    'Hans Rosling, Ola Rosling, Anna Rosling Rönnlund',
    2,
  ),
  Book(24, 'How Emotions Are Made', 'Lisa Feldman Barrett', 2),
  Book(29, 'Predictably Irrational', 'Dan Ariely', 2),
  Book(35, 'The Righteous Mind', 'Jonathan Haidt', 2),
  Book(67, 'Thinking in Bets', 'Annie Duke', 2),
  Book(73, 'Innate', 'Kevin J. Mitchell', 2),
  Book(77, 'Think Again', 'Adam Grant', 2),
  Book(80, 'Superforecasting', 'Philip E. Tetlock, Dan Gardner', 2),
  Book(84, 'The Scout Mindset', 'Julia Galef', 2),
  Book(85, "The Drunkard's Walk", 'Leonard Mlodinow', 2),
  Book(96, 'The Bias That Divides Us', 'Keith E. Stanovich', 2),
  Book(98, 'Clear Thinking', 'Shane Parrish', 2),
  Book(100, 'Why We Believe', 'Agustín Fuentes', 2),
  Book(103, 'The Book of Why', 'Judea Pearl, Dana Mackenzie', 2),
  Book(111, 'Why We Remember', 'Charan Ranganath', 2),
  Book(118, 'The Ideological Brain', 'Leor Zmigrod', 2),
  // 3. Relationships, Communication & Social Psychology
  Book(54, 'Private Truths, Public Lies', 'Timur Kuran', 3),
  Book(70, 'Survival of the Friendliest', 'Brian Hare, Vanessa Woods', 3),
  Book(71, 'Moral Tribes', 'Joshua Greene', 3),
  Book(72, 'Friendship', 'Lydia Denworth', 3),
  Book(91, 'Change', 'Damon Centola', 3),
  Book(105, 'Talk', 'Alison Wood Brooks', 3),
  Book(107, 'Terror, Love and Brainwashing', 'Alexandra Stein', 3),
  Book(116, 'How Trust Works', 'Peter H. Kim', 3),
  // 4. Productivity, Learning & Career Development
  Book(22, 'Deep Work', 'Cal Newport', 4),
  Book(25, 'Linchpin', 'Seth Godin', 4),
  Book(39, 'How to Read a Book', 'Mortimer J. Adler, Charles Van Doren', 4),
  Book(42, 'The Checklist Manifesto', 'Atul Gawande', 4),
  Book(55, 'How to Measure Anything', 'Douglas W. Hubbard', 4),
  // 5. Business, Economics & Finance
  Book(5, 'Hit Makers', 'Derek Thompson', 5),
  Book(9, 'The Tipping Point', 'Malcolm Gladwell', 5),
  Book(13, 'Narconomics', 'Tom Wainwright', 5),
  Book(15, 'The Halo Effect', 'Phil Rosenzweig', 5),
  Book(17, 'Freakonomics', 'Steven D. Levitt, Stephen J. Dubner', 5),
  Book(20, 'Utopia for Realists', 'Rutger Bregman', 5),
  Book(30, 'Reinventing the Bazaar', 'John McMillan', 5),
  Book(33, 'Skin in the Game', 'Nassim Nicholas Taleb', 5),
  Book(44, 'Narrative Economics', 'Robert J. Shiller', 5),
  Book(50, 'This Could Be Our Future', 'Yancey Strickler', 5),
  Book(53, 'The Zero Marginal Cost Society', 'Jeremy Rifkin', 5),
  Book(60, 'The Origin of Wealth', 'Eric D. Beinhocker', 5),
  Book(64, 'Radical Markets', 'Eric A. Posner, E. Glen Weyl', 5),
  Book(88, 'How the World Became Rich', 'Mark Koyama, Jared Rubin', 5),
  Book(93, 'Mine!', 'Michael Heller, James Salzman', 5),
  Book(120, 'Value(s)', 'Mark Carney', 5),
  Book(122, 'The Psychology of Money', 'Morgan Housel', 5),
  // 6. Mental Health & Physical Well-Being
  Book(19, 'Being Mortal', 'Atul Gawande', 6),
  Book(27, 'The Emperor of All Maladies', 'Siddhartha Mukherjee', 6),
  Book(36, 'Lost Connections', 'Johann Hari', 6),
  Book(48, 'Why We Sleep', 'Matthew Walker', 6),
  Book(57, 'Good Reasons for Bad Feelings', 'Randolph M. Nesse', 6),
  Book(62, 'The Medicalization of Society', 'Peter Conrad', 6),
  Book(79, 'Breath', 'James Nestor', 6),
  Book(81, 'The Body Keeps the Score', 'Bessel van der Kolk', 6),
  Book(101, 'The Anxious Generation', 'Jonathan Haidt', 6),
  Book(104, 'Dopamine Nation', 'Anna Lembke', 6),
  Book(108, 'Outlive', 'Peter Attia, Bill Gifford', 6),
  // 7. Science, Biology & Evolution
  Book(21, "Darwin's Dangerous Idea", 'Daniel Dennett', 7),
  Book(41, 'The Gene', 'Siddhartha Mukherjee', 7),
  Book(45, 'Other Minds', 'Peter Godfrey-Smith', 7),
  Book(65, 'The Big Ratchet', 'Ruth DeFries', 7),
  Book(76, 'Salt, Fat, Acid, Heat', 'Samin Nosrat', 7),
  Book(106, 'The Genetic Book of the Dead', 'Richard Dawkins', 7),
  Book(121, 'The Mosquito', 'Timothy C. Winegard', 7),
  // 8. World History
  Book(2, 'A History of the World in 6 Glasses', 'Tom Standage', 8),
  Book(4, 'Salt: A World History', 'Mark Kurlansky', 8),
  Book(
    8,
    'Genghis Khan and the Making of the Modern World',
    'Jack Weatherford',
    8,
  ),
  Book(10, 'A Peace to End All Peace', 'David Fromkin', 8),
  Book(18, 'The Gulag Archipelago', 'Aleksandr Solzhenitsyn', 8),
  Book(23, 'Guns, Germs, and Steel', 'Jared Diamond', 8),
  Book(26, 'The Guns of August', 'Barbara W. Tuchman', 8),
  Book(40, 'Ordinary Men', 'Christopher R. Browning', 8),
  Book(43, "Lenin's Tomb", 'David Remnick', 8),
  Book(49, 'Eichmann in Jerusalem', 'Hannah Arendt', 8),
  Book(52, 'The Rape of Nanking', 'Iris Chang', 8),
  Book(86, 'The Bomber Mafia', 'Malcolm Gladwell', 8),
  Book(113, 'Why War?', 'Richard Overy', 8),
  Book(114, 'The Arabs: A History', 'Eugene Rogan', 8),
  // 9. Politics, Governance & International Relations
  Book(7, 'Why Nations Fail', 'Daron Acemoglu, James A. Robinson', 9),
  Book(59, 'On China', 'Henry Kissinger', 9),
  Book(63, 'Inside the Kingdom', 'Robert Lacey', 9),
  Book(69, "India's Founding Moment", 'Madhav Khosla', 9),
  Book(78, 'Upheaval', 'Jared Diamond', 9),
  Book(83, 'Age of Ambition', 'Evan Osnos', 9),
  Book(87, 'The Myth of the Strong Leader', 'Archie Brown', 9),
  Book(90, 'The Narrow Corridor', 'Daron Acemoglu, James A. Robinson', 9),
  Book(97, 'On Tyranny', 'Timothy Snyder', 9),
  Book(99, 'How Civil Wars Start', 'Barbara F. Walter', 9),
  Book(102, 'The Most Human Right', 'Eric Heinze', 9),
  Book(109, 'Leadership', 'Henry Kissinger', 9),
  Book(115, 'Chinese Statecraft in a Changing World', 'Jean Dong', 9),
  Book(119, 'The Priority of Democracy', 'Jack Knight, James Johnson', 9),
  // 10. Society, Philosophy & Ethics
  Book(56, 'Enlightenment Now', 'Steven Pinker', 10),
  Book(58, 'Invisible Women', 'Caroline Criado Perez', 10),
  Book(66, 'The Death of Expertise', 'Tom Nichols', 10),
  Book(68, 'The Broken Ladder', 'Keith Payne', 10),
  Book(75, 'The Tyranny of Merit', 'Michael J. Sandel', 10),
  Book(82, 'Intellectuals and Society', 'Thomas Sowell', 10),
  Book(112, 'The Quest for Cosmic Justice', 'Thomas Sowell', 10),
  // 11. Iran & Regional Studies
  Book(34, 'Iran, the Short-Term Society', 'Homa Katouzian', 11),
  Book(89, 'The Travel Diary of Ebrahim Beg', "Zeyn al-Abedin Maraghe'i", 11),
  Book(92, 'Development Strategy in Iran', 'Mojtaba Lashkarbolouki', 11),
  Book(94, 'The Places in Between', 'Rory Stewart', 11),
  // 12. Technology, Data & Future Studies
  Book(3, 'Everybody Lies', 'Seth Stephens-Davidowitz', 12),
  Book(31, 'The Inevitable', 'Kevin Kelly', 12),
  Book(61, 'No Filter', 'Sarah Frier', 12),
  // 13. Education & Parenting
  Book(95, 'The Gardener and the Carpenter', 'Alison Gopnik', 13),
];

final Map<int, Book> _byEpisode = {for (final b in books) b.episode: b};

/// Book episodes whose feed entry has no episode number: matched by a
/// distinctive part of the Persian title.
const _titleKeys = <String, int>{
  'چرا باور داریم': 100,
  'انسانی‌ترین حق': 102,
  'علم نوین علت و معلول': 103,
  'ژنتیک مردگان': 106,
  'خرده آزمایش': 110,
  'خرده‌آزمایش': 110,
  'کشورداری به سبک چینی': 115,
  'ساز و کار اعتماد': 116,
  'خلاصه کتاب پشه': 121,
};

final _numberPrefix = RegExp(r'^\s*\d+\s*-\s*(\d+)');

/// The book-summary episode number of [e] (from the feed, the "6-89"
/// title prefix, or a known title), or null for other episodes.
int? bookNumber(Episode e) {
  if (e.isBlog) return null;
  final n = e.number;
  if (n != null && _byEpisode.containsKey(n)) return n;
  final m = _numberPrefix.firstMatch(e.title);
  if (m != null) {
    final p = int.parse(m.group(1)!);
    if (_byEpisode.containsKey(p)) return p;
  }
  for (final k in _titleKeys.entries) {
    if (e.title.contains(k.key)) return k.value;
  }
  return null;
}

Book? bookFor(Episode e) {
  final n = bookNumber(e);
  return n == null ? null : _byEpisode[n];
}

BookCategory categoryOf(Episode e) {
  final b = bookFor(e);
  return b == null ? otherCategory : categoryById(b.category);
}

/// Groups episodes by category (book summaries once per book, newest
/// upload wins; everything else goes to [otherCategory]).
Map<int, List<Episode>> groupByCategory(List<Episode> episodes) {
  final out = <int, List<Episode>>{};
  final seenBooks = <int>{};
  for (final e in episodes) {
    if (e.isBlog || !e.hasAudio) continue;
    final b = bookFor(e);
    if (b != null && !seenBooks.add(b.episode)) continue;
    (out[b?.category ?? 0] ??= []).add(e);
  }
  for (final list in out.values) {
    list.sort((a, b) => b.published.compareTo(a.published));
  }
  return out;
}
