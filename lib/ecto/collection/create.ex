defmodule Rivet.Ecto.Collection.Create do
  @moduledoc false

  defmacro __using__(opts) do
    quote location: :keep, bind_quoted: [opts: opts] do
      ##########################################################################
      @spec create(map) :: model_p_result | ecto_p_result
      def create(attrs \\ %{}, opts \\ []) do
        with {:ok, attrs} <- @model.change_prep(nil, attrs) do
          attrs
          |> @model.build()
          |> @repo.insert(opts)
          |> @model.create_post(attrs)
          |> @model.change_post(attrs)
        end
      end

      def insert(a, b), do: @repo.insert(a, b)
    end
  end
end
