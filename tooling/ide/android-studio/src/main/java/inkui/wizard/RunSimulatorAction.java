package inkui.wizard;

import com.intellij.execution.ExecutionException;
import com.intellij.execution.RunContentExecutor;
import com.intellij.execution.configurations.GeneralCommandLine;
import com.intellij.execution.process.OSProcessHandler;
import com.intellij.ide.trustedProjects.TrustedProjects;
import com.intellij.ide.util.PropertiesComponent;
import com.intellij.openapi.actionSystem.ActionUpdateThread;
import com.intellij.openapi.actionSystem.AnAction;
import com.intellij.openapi.actionSystem.AnActionEvent;
import com.intellij.openapi.project.DumbAware;
import com.intellij.openapi.project.Project;
import com.intellij.openapi.ui.Messages;
import com.intellij.openapi.util.SystemInfo;
import java.nio.file.Files;
import java.nio.file.Path;
import javax.swing.JFileChooser;
import org.jetbrains.annotations.NotNull;

public final class RunSimulatorAction extends AnAction implements DumbAware {
    @Override
    public @NotNull ActionUpdateThread getActionUpdateThread() {
        return ActionUpdateThread.BGT;
    }

    @Override
    public void update(@NotNull AnActionEvent event) {
        event.getPresentation().setEnabledAndVisible(SystemInfo.isMac && findProject(event.getProject()) != null);
    }

    @Override
    public void actionPerformed(@NotNull AnActionEvent event) {
        Project project = event.getProject();
        Path workingDirectory = findProject(project);
        if (!SystemInfo.isMac || workingDirectory == null) return;
        if (!TrustedProjects.isProjectTrusted(project)) {
            Messages.showErrorDialog(project, "Trust this project before launching the simulator.", "Inku Simulator");
            return;
        }
        PropertiesComponent settings = PropertiesComponent.getInstance();
        String savedSdk = settings.getValue("inkui.wizard.sdk", "");
        Path cli = savedSdk.isBlank() ? null : Path.of(savedSdk).resolve("bin/inku");
        if (cli == null || !Files.isRegularFile(cli)) {
            JFileChooser chooser = new JFileChooser(savedSdk);
            chooser.setDialogTitle("Choose the Inku SDK folder");
            chooser.setFileSelectionMode(JFileChooser.DIRECTORIES_ONLY);
            if (chooser.showOpenDialog(null) != JFileChooser.APPROVE_OPTION) return;
            Path sdk = chooser.getSelectedFile().toPath();
            cli = sdk.resolve("bin/inku");
            if (!Files.isRegularFile(cli)) {
                Messages.showErrorDialog(project, "Choose the SDK folder containing bin/inku.", "Inku Simulator");
                return;
            }
            settings.setValue("inkui.wizard.sdk", sdk.toString());
        }
        try {
            var command = new GeneralCommandLine("/bin/sh", cli.toString(), "run")
                .withWorkDirectory(workingDirectory.toFile());
            var process = new OSProcessHandler(command);
            new RunContentExecutor(project, process).withTitle("Inku Simulator").run();
        } catch (ExecutionException error) {
            Messages.showErrorDialog(project, error.getMessage(), "Inku Simulator");
        }
    }

    private static Path findProject(Project project) {
        if (project == null || project.getBasePath() == null) return null;
        Path directory = Path.of(project.getBasePath());
        return Files.isRegularFile(directory.resolve("ink.json")) ? directory : null;
    }
}
