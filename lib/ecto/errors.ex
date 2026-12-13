defmodule Rivet.Ecto.Errors do
  @moduledoc """
  Helper module for working with ok/error tuples

  Contributor: Mark Erickson
  """

  require Logger

  def convert_error_changeset(x) do
    format_changeset(x)
  rescue
    err ->
      Exception.format(:error, err, __STACKTRACE__)
  end

  ##############################################################################
  @spec format_changeset(result :: term | {:error, Ecto.Changeset.t()} | Ecto.Changeset.t()) ::
          term | {:error, String.t()} | String.t()
  def format_changeset({:error, %Ecto.Changeset{} = changeset}) do
    {:error, format_changeset(changeset)}
  end

  def format_changeset(%Ecto.Changeset{} = changeset) do
    Enum.join(errors_to_list(changeset), ", ")
  end

  def format_changeset(other), do: other

  ##############################################################################
  @spec errors_to_list(Ecto.Changeset.t()) :: list(String.t())
  def errors_to_list(%Ecto.Changeset{} = changeset) do
    changeset_errors_to_map(changeset)
    |> flatten_errors([], [])
  end

  ##############################################################################
  @spec changeset_errors_to_map(Ecto.Changeset.t()) :: map()
  def changeset_errors_to_map(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
      Enum.reduce(opts, msg, fn {key, value}, acc ->
        String.replace(acc, "%{#{key}}", Rivet.Utils.UniformLogFormat.data2txt(value))
      end)
    end)
  end

  ##############################################################################
  defp flatten_errors(errs, prefix, out) when is_map(errs) do
    Enum.reduce(errs, out, fn {key, value}, acc ->
      flatten_errors(value, [to_string(key) | prefix], acc)
    end)
  end

  defp flatten_errors(errs, prefix, out) when is_list(errs) do
    Enum.reduce(errs, out, &flatten_errors(&1, prefix, &2))
  end

  defp flatten_errors(msg, prefix, out) when is_binary(msg) do
    ["#{Enum.join(Enum.reverse(prefix), ".")} #{msg}" | out]
  end

  ##############################################################################
  def log_error({:ok, _} = pass, _src), do: pass

  def log_error({:error, %Ecto.Changeset{} = chgset}, src),
    do: log_error({:error, convert_error_changeset(chgset)}, src)

  def log_error({:error, error} = pass, src) do
    Logger.warning(error, src: src)
    pass
  end
end
