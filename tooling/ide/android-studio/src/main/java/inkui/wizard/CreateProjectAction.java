package inkui.wizard;

import com.intellij.execution.configurations.GeneralCommandLine;
import com.intellij.execution.process.CapturingProcessHandler;
import com.intellij.ide.impl.ProjectUtil;
import com.intellij.ide.util.PropertiesComponent;
import com.intellij.openapi.actionSystem.AnAction;
import com.intellij.openapi.actionSystem.AnActionEvent;
import com.intellij.openapi.application.ApplicationManager;
import com.intellij.openapi.project.DumbAware;
import com.intellij.openapi.project.Project;
import com.intellij.openapi.ui.DialogWrapper;
import com.intellij.openapi.ui.Messages;
import com.intellij.openapi.ui.ValidationInfo;
import com.intellij.ui.components.JBLabel;
import com.intellij.ui.components.JBTextField;
import com.intellij.util.ui.FormBuilder;
import java.awt.BorderLayout;
import java.nio.file.Files;
import java.nio.file.InvalidPathException;
import java.nio.file.LinkOption;
import java.nio.file.Path;
import javax.swing.JButton;
import javax.swing.JComponent;
import javax.swing.JFileChooser;
import javax.swing.JPanel;
import org.jetbrains.annotations.NotNull;

public final class CreateProjectAction extends AnAction implements DumbAware {
    @Override
    public void actionPerformed(@NotNull AnActionEvent event) {
        Project currentProject = event.getProject();
        Wizard wizard = new Wizard(currentProject);
        if (!wizard.showAndGet()) return;

        Path sdk = Path.of(wizard.sdk.getText().trim()).toAbsolutePath();
        Path parent = Path.of(wizard.parent.getText().trim()).toAbsolutePath();
        Path project = parent.resolve(wizard.name.getText());
        ApplicationManager.getApplication().executeOnPooledThread(() -> {
            try {
                var command = new GeneralCommandLine(
                    "/bin/sh", sdkLauncher(sdk).toString(), "create", project.toString()
                );
                var output = new CapturingProcessHandler(command).runProcess(180000);
                if (output.isTimeout() || output.getExitCode() != 0) {
                    showError(output.isTimeout() ? "Project creation timed out." : output.getStderr().strip());
                    return;
                }
                ApplicationManager.getApplication().invokeLater(() -> {
                    PropertiesComponent settings = PropertiesComponent.getInstance();
                    settings.setValue("inkui.wizard.sdk", sdk.toString());
                    settings.setValue("inkui.wizard.parent", parent.toString());
                    ProjectUtil.openOrImport(project, currentProject, true);
                });
            } catch (Exception error) {
                showError(error.getMessage());
            }
        });
    }

    private static Path sdkLauncher(Path sdk) {
        Path launcher = sdk.resolve("bin/inku");
        return Files.isRegularFile(launcher) ? launcher : sdk.resolve("ink");
    }

    private static void showError(String message) {
        ApplicationManager.getApplication().invokeLater(
            () -> Messages.showErrorDialog(message == null || message.isBlank()
                ? "The Inku CLI could not create the project." : message, "Inku Project")
        );
    }

    private static final class Wizard extends DialogWrapper {
        private final JBTextField sdk = new JBTextField(36);
        private final JBTextField parent = new JBTextField(36);
        private final JBTextField name = new JBTextField("my_reader", 36);

        Wizard(Project project) {
            super(project);
            PropertiesComponent settings = PropertiesComponent.getInstance();
            sdk.setText(settings.getValue("inkui.wizard.sdk", ""));
            parent.setText(settings.getValue("inkui.wizard.parent", System.getProperty("user.home")));
            setTitle("New Inku Project");
            setOKButtonText("Create");
            init();
        }

        @Override
        protected JComponent createCenterPanel() {
            return FormBuilder.createFormBuilder()
                .addLabeledComponent(new JBLabel("Inku SDK folder"), folderField(sdk))
                .addLabeledComponent(new JBLabel("Project name"), name)
                .addLabeledComponent(new JBLabel("Parent folder"), folderField(parent))
                .getPanel();
        }

        @Override
        public JComponent getPreferredFocusedComponent() {
            return sdk.getText().isBlank() ? sdk : name;
        }

        @Override
        protected ValidationInfo doValidate() {
            if (!name.getText().matches("[a-z][a-z0-9_]{0,39}")) {
                return new ValidationInfo("Use up to 40 lowercase letters, digits and underscores.", name);
            }
            try {
                if (sdk.getText().isBlank() || !Files.isRegularFile(sdkLauncher(Path.of(sdk.getText().trim())))) {
                    return new ValidationInfo("Choose the Inku SDK folder containing bin/inku.", sdk);
                }
                Path directory = Path.of(parent.getText().trim());
                if (parent.getText().isBlank() || !Files.isDirectory(directory)) {
                    return new ValidationInfo("Choose an existing parent folder.", parent);
                }
                if (Files.exists(directory.resolve(name.getText()), LinkOption.NOFOLLOW_LINKS)) {
                    return new ValidationInfo("A file or folder with this name already exists.", name);
                }
            } catch (InvalidPathException error) {
                return new ValidationInfo("Choose a valid folder path.");
            }
            return null;
        }

        private JComponent folderField(JBTextField field) {
            JPanel panel = new JPanel(new BorderLayout(8, 0));
            JButton browse = new JButton("Browse…");
            browse.addActionListener(event -> {
                JFileChooser chooser = new JFileChooser(field.getText());
                chooser.setFileSelectionMode(JFileChooser.DIRECTORIES_ONLY);
                if (chooser.showOpenDialog(panel) == JFileChooser.APPROVE_OPTION) {
                    field.setText(chooser.getSelectedFile().getAbsolutePath());
                }
            });
            panel.add(field, BorderLayout.CENTER);
            panel.add(browse, BorderLayout.EAST);
            return panel;
        }
    }
}
