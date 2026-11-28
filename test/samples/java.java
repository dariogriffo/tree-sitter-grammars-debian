package demo;

import java.util.List;

public class Demo {
    private final int x;

    public Demo(int x) { this.x = x; }

    public int sum(List<Integer> xs) {
        return xs.stream().mapToInt(Integer::intValue).sum() + x;
    }
}
