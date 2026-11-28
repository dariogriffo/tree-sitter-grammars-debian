defmodule Demo do
  @moduledoc "A demo."

  def greet(%{name: name}) when is_binary(name) do
    "Hello, #{name}"
  end

  def sum(list), do: Enum.reduce(list, 0, &(&1 + &2))
end
