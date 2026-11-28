import os


class Point:
    def __init__(self, x: int) -> None:
        self.x = x


def main() -> None:
    p = Point(1)
    print(f"{p.x} {os.sep}")


if __name__ == "__main__":
    main()
