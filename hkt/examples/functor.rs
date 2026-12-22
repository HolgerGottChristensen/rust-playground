// `I<%J>` is a higher-kinded parameter: a type that takes a type.
trait Functor<T, I<%J>> {
    fn fmap<U>(self, f: impl Fn(T) -> U) -> I<U>;
}

impl<T> Functor<T, Option<%J>> for Option<T> {
    fn fmap<U>(self, f: impl Fn(T) -> U) -> Option<U> {
        self.map(f)
    }
}

impl<T> Functor<T, Vec<%J>> for Vec<T> {
    fn fmap<U>(self, f: impl Fn(T) -> U) -> Vec<U> {
        self.into_iter().map(f).collect()
    }
}

fn main() {
    println!("{:?}", Some(20).fmap(|x| x + 1));
    println!("{:?}", vec![1, 2, 3].fmap(|x| x as f64 / 2.0));
}
