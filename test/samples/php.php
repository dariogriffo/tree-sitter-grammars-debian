<?php

namespace Demo;

/**
 * @param int $a
 * @return int
 */
function twice(int $a): int
{
    return $a * 2;
}

class Point
{
    public function __construct(private int $x) {}
}

echo twice(2);
