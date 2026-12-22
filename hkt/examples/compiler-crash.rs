// Trait objects of higher-kinded traits crash the prototype compiler.
trait A<I<%J>> { fn f(&self) -> I<u32>; }
fn g(x: &dyn A<Option<%J>>) -> Option<u32> { x.f() }
impl A<Option<%J>> for u8 { fn f(&self) -> Option<u32> { Some(1) } }
fn main() { println!("{:?}", g(&1u8)); }
