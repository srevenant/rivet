defmodule Rivet.Ecto.Collection.Update do
  @moduledoc false

  import Transmogrify

  defmacro __using__(opts) do
    quote location: :keep, bind_quoted: [opts: opts] do
      ##########################################################################
      @spec update(@model.t, changes :: map() | keyword(), ecto_opts :: keyword()) ::
              model_p_result() | ecto_p_result()

      def update(item, attrs, ecto_opts \\ [])

      def update(%@model{} = item, attrs, ecto_opts) when is_map(attrs) do
        with {:ok, attrs} <- change_prep(item, attrs) do
          item
          |> changeset(attrs)
          |> @repo.update(ecto_opts)
          |> change_post(attrs)
        end
      end

      def update(%@model{} = item, attrs, ecto_opts) when is_list(attrs),
        do: update(item, Map.new(attrs), ecto_opts)

      ##########################################################################
      @spec update!(@model.t(), changes :: map() | keyword(), ecto_opts :: keyword()) ::
              @model.t()
      def update!(item, attrs, ecto_opts \\ [])

      def update!(item, attrs, ecto_opts) when is_map(attrs) do
        case update(item, attrs, ecto_opts) do
          {:ok, out} ->
            out

          {:error, %Ecto.Changeset{} = changeset} ->
            raise Ecto.InvalidChangesetError, action: :update, changeset: changeset

          {:error, error} when is_exception(error) or is_binary(error) ->
            raise error

          {:error, error} ->
            raise RuntimeError, message: inspect(error)
        end
      end

      def update!(%@model{} = item, attrs, ecto_opts) when is_list(attrs),
        do: update!(item, Map.new(attrs), ecto_opts)

      ##########################################################################
      def update_all!(clauses, set) when is_list(clauses),
        do: from(@model, where: ^clauses) |> @repo.update_all(set)

      def update_all!(query, set), do: @repo.update_all(query, set)

      # many instead of all to address compatability issues since we made it idiomatic
      def update_many(what, set) do
        {:ok, update_all!(what, set)}
      rescue
        err -> {:error, err}
      end

      @spec update_fill(@model.t, attrs :: map) :: model_p_result | ecto_p_result
      def update_fill(%@model{} = item, attrs) do
        update(item, transmogrify(attrs, %{no_nil_value: true}))
      end

      ##########################################################################
      @spec replace(map, Keyword.t()) :: model_p_result | ecto_p_result
      def replace(attrs, []), do: create(attrs)

      def replace(attrs, clauses) do
        case one(clauses) do
          {:error, _} ->
            create(attrs)

          {:ok, item} ->
            update(item, attrs)
        end
      end

      # on update DELETE the original item, to get cascading cleanup of related
      # tables.  Can be dangerous if you aren't aware of the impact
      @spec drop_replace(map, Keyword.t()) :: model_p_result | ecto_p_result
      def drop_replace(attrs, clauses) do
        case one(clauses) do
          {:error, _} ->
            create(attrs)

          {:ok, item} ->
            with {:ok, _} <- delete(item) do
              create(attrs)
            end
        end
      end

      @doc """
      Similar to replace, but it doesn't remove existing values if the attrs has nil
      """
      @spec replace_fill(map, Keyword.t()) :: model_p_result | ecto_p_result
      def replace_fill(attrs, clauses) do
        case one(clauses) do
          {:error, _} ->
            create(attrs)

          {:ok, item} ->
            update_fill(item, attrs)
        end
      end

      @spec upsert(map) :: model_p_result | ecto_p_result
      def upsert(attrs, on_conflict \\ :nothing) do
        attrs
        |> @model.build()
        |> @repo.insert(on_conflict: on_conflict)
      end
    end
  end
end
