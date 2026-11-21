defmodule Rivet.Test.Migration.PathTest do
  use Rivet.Test.Case

  # I haven't fully reviewed this test, it came from GPT. yikes. -BJG
  alias Rivet.Migration.Load

  @app :rivet_release_fixture

  setup do
    fixtures = Path.expand("test/fixtures")
    root = Path.join(System.tmp_dir!(), "rivet-release-#{System.unique_integer([:positive])}")
    app_root = Path.join(root, "#{@app}-0.1.0")
    ebin = Path.join(app_root, "ebin")
    priv = Path.join(app_root, "priv")

    File.mkdir_p!(ebin)
    File.cp_r!(Path.join(fixtures, "app1/priv"), priv)

    File.write!(Path.join(ebin, "#{@app}.app"), """
    {application, rivet_release_fixture,
     [{vsn, "0.1.0"}, {modules, []}, {applications, [kernel, stdlib]}]}.
    """)

    true = :code.add_patha(String.to_charlist(ebin))
    :ok = Application.ensure_loaded(@app)

    on_exit(fn ->
      Application.delete_env(@app, :rivet)
      Application.unload(@app)
      :code.del_path(String.to_charlist(ebin))
      File.rm_rf!(root)
    end)

    %{
      root: root,
      priv: priv,
      app1: Path.join(fixtures, "app1"),
      app2: Path.join(fixtures, "app2")
    }
  end

  test "defaults to the installed application's priv even outside the project", ctx do
    manifest = Path.join(ctx.priv, "rivet/migrations/migrations.exs")
    File.write!(manifest, ~s([[include: "pinky", prefix: 400]]\n))

    File.cd!(ctx.root, fn ->
      assert {:ok, migs} = Load.prepare_project_migrations([], @app)
      assert length(migs) == 4
      assert Enum.all?(migs, &File.regular?(&1.path))
      assert Enum.all?(migs, &String.starts_with?(&1.path, ctx.priv <> "/"))
    end)
  end

  test "external override preserves the default application's priv path", ctx do
    File.cd!(ctx.root, fn ->
      assert {:ok, migs} = Load.prepare_project_migrations([app2_override: ctx.app2], @app)
      assert length(migs) == 5
      assert Enum.all?(migs, &File.regular?(&1.path))

      assert Enum.find(migs, &(&1.module == App1.Pinky.Base)).path ==
               Path.join(ctx.priv, "rivet/migrations/pinky/base.exs")

      assert Enum.find(migs, &(&1.module == App2.Yoink.Migrations.Base)).path ==
               Path.join(ctx.app2, "priv/rivet/migrations/yoink/base.exs")
    end)
  end

  test "explicit base_dir takes precedence over the installed app", ctx do
    opts = [base_dir: ctx.app1, app2_override: ctx.app2]
    assert {:ok, migs} = Load.prepare_project_migrations(opts, @app)

    assert Enum.find(migs, &(&1.module == App1.Pinky.Base)).path ==
             Path.join(ctx.app1, "priv/rivet/migrations/pinky/base.exs")
  end

  test "root application override takes precedence over the installed app", ctx do
    opts = [rivet_release_fixture_override: ctx.app1, app2_override: ctx.app2]
    assert {:ok, migs} = Load.prepare_project_migrations(opts, @app)

    assert Enum.find(migs, &(&1.module == App1.Pinky.Base)).path ==
             Path.join(ctx.app1, "priv/rivet/migrations/pinky/base.exs")
  end

  test "explicit absolute priv_dir takes precedence", ctx do
    opts = [priv_dir: Path.join(ctx.app1, "priv"), app2_override: ctx.app2]
    assert {:ok, migs} = Load.prepare_project_migrations(opts, @app)

    assert Enum.find(migs, &(&1.module == App1.Pinky.Base)).path ==
             Path.join(ctx.app1, "priv/rivet/migrations/pinky/base.exs")
  end

  test "application-configured priv_dir takes precedence", ctx do
    Application.put_env(@app, :rivet, priv_dir: Path.join(ctx.app1, "priv"))

    assert {:ok, migs} = Load.prepare_project_migrations([app2_override: ctx.app2], @app)

    assert Enum.find(migs, &(&1.module == App1.Pinky.Base)).path ==
             Path.join(ctx.app1, "priv/rivet/migrations/pinky/base.exs")
  end

  test "explicit options override the application config", ctx do
    Application.put_env(@app, :rivet, priv_dir: Path.join(ctx.root, "missing"))
    opts = [priv_dir: Path.join(ctx.app1, "priv"), app2_override: ctx.app2]

    assert {:ok, migs} = Load.prepare_project_migrations(opts, @app)
    assert length(migs) == 5
    assert Enum.all?(migs, &File.regular?(&1.path))
  end

  test "external override does not require an installed external application" do
    assert Rivet.Migration.Config.get_app_dir(
             %{rivet_uninstalled_fixture_override: "/tmp/fixture"},
             :rivet_uninstalled_fixture
           ) == "/tmp/fixture"
  end

  test "missing migration manifest returns a useful error", ctx do
    File.rm!(Path.join(ctx.priv, "rivet/migrations/migrations.exs"))

    assert {:error, "Rivet file migrations does not exist"} =
             Load.prepare_project_migrations([], @app)
  end
end
