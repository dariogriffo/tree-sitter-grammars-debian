module Demo
  class Point
    attr_reader :x

    def initialize(x)
      @x = x
    end

    def to_s = "Point(#{x})"
  end
end

puts Demo::Point.new(1)
