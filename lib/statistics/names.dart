/// The name in the code. Some enums also have a name for the user.
String nameOf(Enum value) => inSnakeCase(value.name);

Set<String> namesOf(Iterable<Enum> values) => {for (final value in values) nameOf(value)};

/// As PostHog has its names.
String inSnakeCase(String name) =>
    name.replaceAllMapped(RegExp('[A-Z]'), (match) => '_${match[0]!.toLowerCase()}');
