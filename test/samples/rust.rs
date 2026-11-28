use std::fmt;

struct Point {
    x: i32,
}

impl fmt::Display for Point {
    fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
        write!(f, "({})", self.x)
    }
}

fn main() {
    let p = Point { x: 1 };
    println!("{}", p);
}
