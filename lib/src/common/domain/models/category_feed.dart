class CategoryFeed {
  Feed? feed;

  CategoryFeed({this.feed});

  CategoryFeed.fromJson(Map<String, dynamic> json) {
    feed = Feed.fromJson(json['feed'] as Map<String, dynamic>);
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (feed != null) 'feed': feed!.toJson(),
    };
  }

  @override
  String toString() {
    return 'CategoryFeed(feed: $feed)';
  }
}

class Feed {
  Id? title;
  List<Entry>? entry;

  Feed({this.title, this.entry});

  Feed.fromJson(Map<String, dynamic> json) {
    title = Id(t: json['title'] as String);
    entry = (json['entries'] as List<dynamic>)
        .map((value) => Entry.fromJson(value as List<dynamic>))
        .toList(growable: false);
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (title != null) 'title': title!.t,
      if (entry != null)
        'entries': entry!.map((value) => value.toJson()).toList(),
    };
  }

  @override
  String toString() {
    return 'Feed(title: $title, entry: $entry)';
  }
}

class Id {
  String? t;

  Id({this.t});

  Map<String, dynamic> toJson() {
    return <String, dynamic>{r'$t': t};
  }

  @override
  String toString() {
    return 'Id(t: $t)';
  }
}

class Entry {
  Id? title;
  Id? id;
  Author1? author;
  Id? summary;
  List<Category>? category;
  List<Link1>? link;

  Entry({
    this.title,
    this.id,
    this.author,
    this.summary,
    this.category,
    this.link,
  });

  Entry.fromJson(List<dynamic> row) {
    title = Id(t: row[0] as String);
    id = Id(t: row[1] as String);
    author = Author1(name: Id(t: row[2] as String));
    category = (row[3] as List<dynamic>)
        .map((value) => Category(label: value as String))
        .toList(growable: false);
    link = <Link1>[
      Link1(href: row[4] as String),
      Link1(href: row[5] as String),
    ];
    summary = Id(t: row[6] as String);
  }

  List<Object> toJson() {
    return <Object>[
      title?.t ?? '',
      id?.t ?? '',
      author?.name?.t ?? '',
      category?.map((value) => value.label ?? '').toList(growable: false) ??
          const <String>[],
      link?[0].href ?? '',
      link?[1].href ?? '',
      summary?.t ?? '',
    ];
  }

  @override
  String toString() {
    return 'Entry(title: $title, id: $id, author: $author, summary: $summary, category: $category, link: $link)';
  }
}

class Author1 {
  Id? name;

  Author1({this.name});

  @override
  String toString() {
    return 'Author1(name: $name)';
  }
}

class Category {
  String? label;

  Category({this.label});

  @override
  String toString() {
    return 'Category(label: $label)';
  }
}

class Link1 {
  String? href;

  Link1({this.href});

  @override
  String toString() {
    return 'Link1(href: $href)';
  }
}
