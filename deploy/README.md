# Deploy the dashboard to IIS

GitHub Actions builds and packages the dashboard for pull requests to `master` and pushes to `master`. A manually dispatched run on `master` publishes a versioned IIS release. A scheduled task on the IIS server downloads and deploys the newest release.

## Set up the IIS server once

1. Start with an existing working CablewayTelemetry dashboard site and its .NET 10 IIS Hosting Bundle. Keep its `web.config`, environment settings, app pool identity, and SQL connection on the server.
2. Copy [Update-IisDashboard.ps1](Update-IisDashboard.ps1) to a folder outside the site, such as `C:\CablewayDeploy`. Pre-create a separate deployment state folder outside IIS. Give the Windows account that runs deployment Modify permission on the site and the state folder. The account also needs read access to the script and outbound HTTPS access to GitHub.
3. Run the script once from PowerShell on the IIS server using the site's actual **Physical path** and a URL that returns HTTP 200 when the dashboard is running. Use the IIS URL directly if the public address goes through a reverse proxy or load balancer.

   ~~~powershell
   & 'C:\CablewayDeploy\Update-IisDashboard.ps1' -SitePath 'C:\inetpub\CablewayDashboard' -StateDirectory 'C:\CablewayDeploy\state' -HealthUrl 'https://your-iis-dashboard.example/'
   ~~~

4. In Task Scheduler, run the same script every five minutes. Set **Program/script** to `powershell.exe` and **Add arguments** to the line below with your paths and URL. Choose **Run whether user is logged on or not** and **Do not start a new instance**.

   ~~~text
   -NoProfile -NonInteractive -File "C:\CablewayDeploy\Update-IisDashboard.ps1" -SitePath "C:\inetpub\CablewayDashboard" -StateDirectory "C:\CablewayDeploy\state" -HealthUrl "https://your-iis-dashboard.example/"
   ~~~

## Release a dashboard update

In GitHub, open **Actions → Dashboard CI and IIS release → Run workflow** and select **master**. When the release job succeeds, the server deploys it at its next scheduled check. Each release is marked as a pre-release and carries the commit SHA in its notes. The package is public and contains the application binaries and static assets. App settings and IIS configuration stay in the existing site folder.

Once the first deployment is verified, set the GitHub Actions repository variable `IIS_AUTO_DEPLOY` to `true` if pushes to `master` should publish a release automatically. Leave it unset to keep release approval as a manual workflow run.

The deployment checks the archive checksum and uses `app_offline.htm` during the copy. It restores the prior files if copying or the HTTP check fails. If recovery itself fails, it keeps the backup in the state folder and prints its location. The HTTP check verifies that IIS can return the page. Confirm live SQL data separately in the dashboard.

Publish the database project separately when a release needs new SQL objects. The Ingestor continues to run and is deployed separately.
