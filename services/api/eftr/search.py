import unicodedata


def searchable(value):
    folded = unicodedata.normalize("NFKD", value.casefold().replace("ı", "i"))
    return "".join(character for character in folded if not unicodedata.combining(character))
