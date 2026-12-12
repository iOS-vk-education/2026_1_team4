struct Dep { let v = 1 }
struct App {
    let dep = Dep()
    let other = dep.v + 1
}
print(App().other)
