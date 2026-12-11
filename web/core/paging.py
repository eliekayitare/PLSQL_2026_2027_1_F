PER_PAGE = 25


def page_from(args, key="page"):
    try:
        return max(1, min(int(args.get(key, 1)), 100000))
    except (TypeError, ValueError):
        return 1


class Pager:
    def __init__(self, total, page, per_page=PER_PAGE):
        self.total = int(total or 0)
        self.per_page = per_page
        self.pages = max(1, -(-self.total // per_page))
        self.page = min(page, self.pages)
        self.offset = (self.page - 1) * per_page
        lo, hi = max(1, self.page - 2), min(self.pages, self.page + 2)
        self.window = list(range(lo, hi + 1))
        self.first = self.offset + 1 if self.total else 0
        self.last = min(self.offset + per_page, self.total)
