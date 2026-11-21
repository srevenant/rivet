defmodule Rivet.Migration.Config do
  import Transmogrify
  require Logger
  use Rivet

  @moduledoc ~S"""
  Optional configurations can be specified as opts, or in the app environment
  under the key `:rivet`

    base_dir   - base folder of the project, for pathing. Defaults to '.'
    lib_dir    - lib folder from base of project. Default: "lib"
    test_dir   - test folder from base of project. Default: "test"
    models_dir - sub-folder in lib_dir for models, default: "#{app_name}"
    priv_dir   - where is 'priv' located

  From this we generate:

    base:          - "Base.Module.Name" for models
    models_root:   - relative path to base for new models. Generated as:
                         "#{lib_dir}/#{app_dir}/#{mod_dir}"
    model_path:    - relative path to model base folder
                         "#{models_root}/#{model_base_name}
    tests_root:    - relative path to base test folder
                         "#{test_dir}/#{app_dir}/#{mod_dir}"
    test_path:     - relative path to model test folder
                         "#{tests_root}/#{model_base_name}"
    base_path:     - base folder for project
  """
  def build(prefs, rivet_conf) do
    case rivet_conf[:app] do
      nil ->
        {:error, "Unable to find app configuration in config?"}

      app ->
        with {:ok, base_dir} <- getdir(:base_dir, prefs, rivet_conf, "."),
             {:ok, lib_dir} <-
               getdir(:lib_dir, prefs, rivet_conf, "lib", base_dir, verify: false),
             {:ok, test_dir} <-
               getdir(:test_dir, prefs, rivet_conf, "test", base_dir, verify: false),
             {:ok, models_dir} <-
               getdir(:models_dir, prefs, rivet_conf, "#{app}", nil, verify: false),
             base <- getconf!(:base, prefs, rivet_conf, modulename(models_dir)),
             {:ok, paths} <- get_roots(models_dir, lib_dir, test_dir) do
          # partial, we'll do a second pass...
          optsd =
            Map.new(prefs)
            |> Map.merge(%{base_dir, lib_dir, test_dir, models_dir, priv_dir: nil, mig_dir: nil})

          priv_root = Map.get(optsd, :"#{app}_override", base_dir)

          # priv_root =
          #   case Map.fetch(optsd, :"#{app}_override") do
          #     {:ok, path} ->
          #       path
          #
          #     :error ->
          #       if File.dir?(Path.join(base_dir, "priv")),
          #         do: base_dir,
          #         else: Application.app_dir(app)
          #   end

          with {:ok, priv_dir} <-
                 getdir(:priv_dir, prefs, rivet_conf, "priv", priv_root, verify: false),
               {:ok, mig_dir} <- valid_dir([priv_dir, "rivet/migrations"], "migrations", false) do
            optsd = %{optsd | priv_dir, mig_dir}

            fwd_opts =
              Map.drop(optsd, [:base_dir, :lib_dir, :test_dir, :models_dir, :priv_dir, :mig_dir])

            {:ok,
             %{
               optsd,
               app,
               base,
               base_path: optsd[:base_dir],
               opts: Map.to_list(optsd),
               fwd_opts: Map.to_list(fwd_opts)
             }
             |> Map.merge(paths)}
          end
        end
    end
  end

  # so we can get an empty string not falsey
  defp getdir(key, prefs, conf, default, root \\ nil, opts \\ []) do
    path = getconf!(key, prefs, conf, default)

    if root && Path.type(path) == :relative do
      clean_path([root, path])
    else
      path
    end
    |> valid_dir(key, Keyword.get(opts, :verify, true))
  end

  # wrap Application.get_dir so we can override it for testing
  def get_app_dir(optsd, app),
    do: Map.get_lazy(optsd, :"#{app}_override", fn -> Application.app_dir(app) end)

  # # # # # # #
  def valid_file(list, key, verify? \\ true)

  def valid_file(list, key, verify?) when is_list(list),
    do: clean_path(list) |> valid_file(key, verify?)

  def valid_file(<<path::binary>>, key, true) do
    if File.exists?(path), do: {:ok, path}, else: {:error, "Rivet file #{key} does not exist"}
  end

  def valid_file(<<path::binary>>, _, false), do: {:ok, path}

  # # # # # # #
  def valid_dir(list, key, verify? \\ true)

  def valid_dir(list, key, verify?) when is_list(list),
    do: clean_path(list) |> valid_dir(key, verify?)

  def valid_dir(<<path::binary>>, key, true) do
    if File.dir?(path),
      do: {:ok, path},
      else: {:error, "Rivet dir #{key}=#{path} does not exist"}

    # if File.dir?(path), do: {:ok, path}, else: raise("Rivet dir #{key}=#{path} does not exist")
  end

  def valid_dir(<<path::binary>>, _, false), do: {:ok, path}

  defp getconf!(key, opts, conf, default) do
    case opts[key] do
      nil ->
        case conf[key] do
          nil -> default
          pass -> pass
        end

      pass ->
        pass
    end
  end

  # remove redundant "." paths (just because), and if there is no path make sure its "."
  def clean_path(list) do
    list
    |> Enum.filter(&(&1 != "."))
    |> case do
      [] -> ["."]
      p -> p
    end
    |> Path.join()
  end

  defp get_roots(models_dir, lib_dir, test_dir),
    do:
      {:ok,
       %{
         models_root: clean_path([lib_dir, models_dir]),
         tests_root: clean_path([test_dir, models_dir])
       }}
end
